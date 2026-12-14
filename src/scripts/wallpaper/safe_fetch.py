#!/usr/bin/env python3
"""SSRF-resistant HTTP(S) fetching for online wallpaper search/download.

Every URL -- the initial one and every redirect hop -- is validated before
any connection is made:

- scheme must be http or https, with a hostname and no embedded credentials;
- the port must be a conventional web port (80/443/8080/8443);
- the hostname is resolved and *every* resulting address must be a globally
  routable unicast address (loopback, private, link-local, CGNAT, multicast,
  reserved and documentation ranges are rejected, including IPv4-mapped,
  6to4 and Teredo embeddings of such addresses);
- the TCP connection is then opened to one of the validated addresses
  (DNS pinning), so a rebinding answer between validation and connect
  cannot redirect the request to a private target. TLS still authenticates
  the original hostname via SNI and certificate verification.

Responses are size-capped (including after gzip decompression) and bounded
by an overall deadline.
"""

import http.client
import ipaddress
import os
import socket
import ssl
import sys
import time
import urllib.parse
import zlib

ALLOWED_PORTS = (80, 443, 8080, 8443)
REDIRECT_STATUSES = (301, 302, 303, 307, 308)
_SSL_CONTEXT = ssl.create_default_context()


class UnsafeUrlError(ValueError):
    """The URL (or a redirect target) is not an allowed public web URL."""


class FetchError(Exception):
    """Network/protocol failure, oversized body, or unexpected status."""

    def __init__(self, message, status=0):
        super().__init__(message)
        self.status = status


class Response:
    def __init__(self, status, headers, body, final_url):
        self.status = status
        self.headers = headers  # dict with lowercase keys
        self.body = body
        self.final_url = final_url

    def header(self, name, default=""):
        return self.headers.get(name.lower(), default)


def _is_public_ip(text):
    try:
        ip = ipaddress.ip_address(text)
    except ValueError:
        return False
    if isinstance(ip, ipaddress.IPv6Address):
        embedded = ip.ipv4_mapped or ip.sixtofour
        if embedded is not None:
            return _is_public_ip(str(embedded))
        if ip.teredo is not None:
            server, _client = ip.teredo
            return _is_public_ip(str(server))
    return ip.is_global and not ip.is_multicast and not ip.is_unspecified


def validate_and_resolve(url, resolver=None, allow_private=False):
    """Return (parsed_url, [validated_ip, ...]) or raise UnsafeUrlError.

    DNS failures raise FetchError instead: the URL is well-formed and public
    in intent, it just does not resolve right now.
    """
    if not isinstance(url, str) or not url.strip():
        raise UnsafeUrlError("empty URL")
    parsed = urllib.parse.urlsplit(url.strip())
    if parsed.scheme not in ("http", "https"):
        raise UnsafeUrlError(f"scheme not allowed: {parsed.scheme!r}")
    if parsed.username or parsed.password:
        raise UnsafeUrlError("URLs with embedded credentials are not allowed")
    host = parsed.hostname
    if not host:
        raise UnsafeUrlError("URL has no hostname")
    # Reject inet_aton-style numeric hosts (2130706433, 0x7f000001,
    # 0177.0.0.1, 127.1): resolvers disagree on them, and the canonical
    # dotted-quad / IPv6 forms remain available for legitimate literals.
    labels = host.rstrip(".").split(".")
    if all(label and all(c in "0123456789abcdefxX" for c in label)
           and any(c.isdigit() for c in label) for label in labels):
        try:
            ipaddress.IPv4Address(host)
        except ValueError:
            raise UnsafeUrlError(f"non-canonical numeric host: {host}") from None
    try:
        port = parsed.port
    except ValueError:
        raise UnsafeUrlError("invalid port") from None
    if port is not None and port not in ALLOWED_PORTS and not allow_private:
        # allow_private exists only for tests against a local server; it
        # also lifts the port restriction for that server's random port.
        raise UnsafeUrlError(f"port not allowed: {port}")
    effective_port = port or (443 if parsed.scheme == "https" else 80)

    resolve = resolver or socket.getaddrinfo
    try:
        infos = resolve(host, effective_port, type=socket.SOCK_STREAM)
    except (socket.gaierror, UnicodeError) as exc:
        raise FetchError(f"DNS resolution failed for {host}: {exc}") from exc
    addresses = []
    for info in infos:
        sockaddr = info[4]
        ip = sockaddr[0]
        if ip not in addresses:
            addresses.append(ip)
    if not addresses:
        raise FetchError(f"DNS resolution returned no addresses for {host}")
    if not allow_private:
        for ip in addresses:
            if not _is_public_ip(ip):
                raise UnsafeUrlError(
                    f"{host} resolves to non-public address {ip}"
                )
    return parsed, addresses


def _host_header(parsed):
    host = parsed.hostname or ""
    if ":" in host and not host.startswith("["):
        host = f"[{host}]"
    else:
        try:
            host = host.encode("idna").decode("ascii")
        except (UnicodeError, ValueError):
            pass
    if parsed.port:
        return f"{host}:{parsed.port}"
    return host


def _request_target(parsed):
    path = urllib.parse.quote(parsed.path or "/", safe="/%:@!$&'()*+,;=~-._")
    if parsed.query:
        path += "?" + urllib.parse.quote(parsed.query, safe="=&%:@!$'()*+,;/?~-._")
    return path


def _open_connection(parsed, addresses, timeout):
    port = parsed.port or (443 if parsed.scheme == "https" else 80)
    last_error = None
    for ip in addresses:
        try:
            sock = socket.create_connection((ip, port), timeout=timeout)
        except OSError as exc:
            last_error = exc
            continue
        try:
            if parsed.scheme == "https":
                server_hostname = (parsed.hostname or "").encode("idna").decode("ascii")
                sock = _SSL_CONTEXT.wrap_socket(sock, server_hostname=server_hostname)
            conn = http.client.HTTPConnection(parsed.hostname, port, timeout=timeout)
            conn.sock = sock
            return conn
        except Exception as exc:
            last_error = exc
            try:
                sock.close()
            except OSError:
                pass
    raise FetchError(f"could not connect to {parsed.hostname}: {last_error}")


def _read_capped(resp, max_bytes, deadline, truncate=False):
    if not truncate:
        declared = resp.getheader("Content-Length")
        if declared is not None:
            try:
                if int(declared) > max_bytes:
                    raise FetchError(f"response exceeds {max_bytes} bytes")
            except ValueError:
                pass
    chunks = []
    total = 0
    while total < max_bytes or not truncate:
        if time.monotonic() > deadline:
            raise FetchError("fetch deadline exceeded")
        chunk = resp.read(min(65536, max_bytes - total + 1) if truncate else 65536)
        if not chunk:
            break
        total += len(chunk)
        if total > max_bytes:
            if truncate:
                chunks.append(chunk[:max_bytes - (total - len(chunk))])
                break
            raise FetchError(f"response exceeds {max_bytes} bytes")
        chunks.append(chunk)
    return b"".join(chunks)


def _maybe_gunzip(body, headers, max_bytes):
    if "gzip" not in (headers.get("content-encoding") or "").lower() or not body:
        return body
    try:
        out = zlib.decompressobj(31).decompress(body, max_bytes + 1)
    except zlib.error:
        return body
    if len(out) > max_bytes:
        raise FetchError(f"decompressed response exceeds {max_bytes} bytes")
    return out


def _request_once(url, headers, timeout, max_bytes, deadline,
                  resolver=None, allow_private=False, truncate_body=False):
    parsed, addresses = validate_and_resolve(
        url, resolver=resolver, allow_private=allow_private)
    remaining = deadline - time.monotonic()
    if remaining <= 0:
        raise FetchError("fetch deadline exceeded")
    conn = _open_connection(parsed, addresses, min(timeout, remaining))
    try:
        request_headers = dict(headers or {})
        request_headers["Host"] = _host_header(parsed)
        request_headers.setdefault("Connection", "close")
        conn.request("GET", _request_target(parsed), headers=request_headers)
        resp = conn.getresponse()
        response_headers = {}
        for name, value in resp.getheaders():
            if name.lower() == "set-cookie":
                response_headers.setdefault("_set_cookie", []).append(value)
            else:
                response_headers.setdefault(name.lower(), value)
        if resp.status in REDIRECT_STATUSES and response_headers.get("location"):
            return resp.status, response_headers, b""
        body = _read_capped(resp, max_bytes, deadline, truncate=truncate_body)
        body = _maybe_gunzip(body, response_headers, max_bytes)
        return resp.status, response_headers, body
    except (OSError, http.client.HTTPException) as exc:
        raise FetchError(f"request to {parsed.hostname} failed: {exc}") from exc
    finally:
        try:
            conn.close()
        except Exception:
            pass


def fetch(url, headers=None, timeout=10, max_bytes=8 * 1024 * 1024,
          max_redirects=5, resolver=None, allow_private=False,
          header_provider=None, response_hook=None):
    """GET *url* following validated redirects; return a Response.

    Raises UnsafeUrlError for disallowed URLs/redirect targets and
    FetchError for network failures or oversized bodies. Non-2xx statuses
    are returned, not raised, so callers keep their status handling.
    header_provider(url) may return extra headers per hop (e.g. cookies
    scoped to that host); response_hook(status, headers, url) observes
    every hop, including redirects.
    """
    deadline = time.monotonic() + timeout
    current = url
    for _ in range(max_redirects + 1):
        hop_headers = dict(headers or {})
        if header_provider is not None:
            hop_headers.update(header_provider(current) or {})
        status, response_headers, body = _request_once(
            current, hop_headers, timeout, max_bytes, deadline,
            resolver=resolver, allow_private=allow_private)
        if response_hook is not None:
            response_hook(status, response_headers, current)
        if status in REDIRECT_STATUSES and response_headers.get("location"):
            current = urllib.parse.urljoin(current, response_headers["location"])
            continue
        return Response(status, response_headers, body, current)
    raise FetchError("too many redirects")


def fetch_to_file(url, out_path, headers=None, timeout=25,
                  max_bytes=32 * 1024 * 1024, max_redirects=5,
                  allowed_content_types=None, resolver=None,
                  allow_private=False):
    """Stream *url* to *out_path* with a hard size cap.

    allowed_content_types, when given, is a predicate on the lowercased
    Content-Type value ("" when absent); a rejected type raises FetchError
    before the body is written. Returns the final Response metadata with an
    empty body.
    """
    deadline = time.monotonic() + timeout
    current = url
    for _ in range(max_redirects + 1):
        parsed, addresses = validate_and_resolve(
            current, resolver=resolver, allow_private=allow_private)
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise FetchError("fetch deadline exceeded")
        conn = _open_connection(parsed, addresses, min(timeout, remaining))
        try:
            request_headers = dict(headers or {})
            request_headers["Host"] = _host_header(parsed)
            request_headers.setdefault("Connection", "close")
            conn.request("GET", _request_target(parsed), headers=request_headers)
            resp = conn.getresponse()
            response_headers = {}
            for name, value in resp.getheaders():
                response_headers.setdefault(name.lower(), value)
            if resp.status in REDIRECT_STATUSES and response_headers.get("location"):
                current = urllib.parse.urljoin(current, response_headers["location"])
                continue
            if resp.status != 200:
                raise FetchError(f"HTTP {resp.status} for {parsed.hostname}",
                                 status=resp.status)
            content_type = (response_headers.get("content-type") or "")
            content_type = content_type.split(";", 1)[0].strip().lower()
            if allowed_content_types is not None and not allowed_content_types(content_type):
                raise FetchError(f"unexpected Content-Type: {content_type or '(none)'}")
            declared = resp.getheader("Content-Length")
            if declared is not None:
                try:
                    if int(declared) > max_bytes:
                        raise FetchError(f"response exceeds {max_bytes} bytes")
                except ValueError:
                    pass
            total = 0
            with open(out_path, "wb") as out:
                while True:
                    if time.monotonic() > deadline:
                        raise FetchError("fetch deadline exceeded")
                    chunk = resp.read(65536)
                    if not chunk:
                        break
                    total += len(chunk)
                    if total > max_bytes:
                        raise FetchError(f"response exceeds {max_bytes} bytes")
                    out.write(chunk)
            return Response(resp.status, response_headers, b"", current)
        except (OSError, http.client.HTTPException) as exc:
            raise FetchError(f"request to {parsed.hostname} failed: {exc}") from exc
        finally:
            try:
                conn.close()
            except Exception:
                pass
    raise FetchError("too many redirects")


def probe(url, headers=None, timeout=10, max_redirects=5,
          resolver=None, allow_private=False):
    """Return (status, headers, first_bytes) reading at most 4 KiB."""
    deadline = time.monotonic() + timeout
    current = url
    for _ in range(max_redirects + 1):
        status, response_headers, body = _request_once(
            current, headers, timeout, 4096, deadline,
            resolver=resolver, allow_private=allow_private, truncate_body=True)
        if status in REDIRECT_STATUSES and response_headers.get("location"):
            current = urllib.parse.urljoin(current, response_headers["location"])
            continue
        return status, response_headers, body
    raise FetchError("too many redirects")


def _cli(argv):
    if len(argv) >= 3 and argv[1] == "probe":
        try:
            status, headers, _body = probe(argv[2], timeout=10)
        except UnsafeUrlError:
            return 2
        except FetchError:
            return 1
        if status != 200:
            return 1
        print(headers.get("content-type", ""))
        return 0
    if len(argv) >= 5 and argv[1] == "get":
        url, out_path = argv[2], argv[3]
        try:
            max_bytes = int(argv[4])
        except ValueError:
            return 2
        headers = {}
        if len(argv) >= 6 and argv[5]:
            headers["Referer"] = argv[5]
        try:
            fetch_to_file(url, out_path, headers=headers, timeout=25,
                          max_bytes=max_bytes)
        except UnsafeUrlError:
            return 2
        except FetchError:
            return 1
        return 0
    print("usage: safe_fetch.py probe URL | get URL OUT MAX_BYTES [REFERER]",
          file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(_cli(sys.argv))
