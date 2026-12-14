import gzip
import http.server
import socket
import tempfile
import threading
import unittest
from pathlib import Path
from unittest.mock import patch

import safe_fetch


def resolver_for(mapping):
    def resolve(host, port, type=socket.SOCK_STREAM):
        ips = mapping[host]
        return [(socket.AF_INET6 if ":" in ip else socket.AF_INET,
                 socket.SOCK_STREAM, 6, "", (ip, port)) for ip in ips]
    return resolve


class ValidationTests(unittest.TestCase):
    def test_non_public_destinations_are_rejected(self):
        cases = {
            "loopback.example": ["127.0.0.1"],
            "private.example": ["192.168.1.10"],
            "linklocal.example": ["169.254.169.254"],
            "cgnat.example": ["100.64.0.1"],
            "mixed.example": ["93.184.216.34", "10.0.0.5"],
            "mapped.example": ["::ffff:127.0.0.1"],
            "v6loopback.example": ["::1"],
            "ula.example": ["fd00::1"],
        }
        for host, ips in cases.items():
            with self.assertRaises(safe_fetch.UnsafeUrlError, msg=host):
                safe_fetch.validate_and_resolve(
                    f"https://{host}/x.jpg", resolver=resolver_for({host: ips}))

    def test_public_destination_is_accepted(self):
        parsed, addresses = safe_fetch.validate_and_resolve(
            "https://cdn.example/x.jpg",
            resolver=resolver_for({"cdn.example": ["93.184.216.34"]}))
        self.assertEqual(addresses, ["93.184.216.34"])
        self.assertEqual(parsed.hostname, "cdn.example")

    def test_scheme_credentials_and_port_are_restricted(self):
        for url in ("file:///etc/passwd", "ftp://cdn.example/x",
                    "https://user:pass@cdn.example/x",
                    "https://cdn.example:22/x", "https://cdn.example:99999/x",
                    "http://2130706433/x", "http://0x7f000001/x"):
            with self.assertRaises(safe_fetch.UnsafeUrlError, msg=url):
                safe_fetch.validate_and_resolve(url)


class FetchTests(unittest.TestCase):
    def setUp(self):
        self.hits = []
        outer = self

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                outer.hits.append(self.path)
                if self.path == "/redir-private":
                    self.send_response(302)
                    self.send_header("Location", "http://169.254.169.254/latest/meta-data/")
                    self.end_headers()
                elif self.path == "/redir-ok":
                    self.send_response(302)
                    self.send_header("Location", "/image.jpg")
                    self.end_headers()
                elif self.path == "/big":
                    body = b"x" * 100000
                    self.send_response(200)
                    self.send_header("Content-Type", "image/jpeg")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                elif self.path == "/gzip-bomb":
                    body = gzip.compress(b"x" * 100000)
                    self.send_response(200)
                    self.send_header("Content-Encoding", "gzip")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                elif self.path == "/html":
                    body = b"<html>nope</html>" * 100
                    self.send_response(200)
                    self.send_header("Content-Type", "text/html")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                else:
                    body = b"\xff\xd8\xff" + b"x" * 2048
                    self.send_response(200)
                    self.send_header("Content-Type", "image/jpeg")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)

            def log_message(self, *args):
                pass

        self.server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.base = f"http://127.0.0.1:{self.port}"

    def tearDown(self):
        self.server.shutdown()

    def test_redirect_to_private_is_blocked(self):
        # The first hop is the local test server, so validation is relaxed
        # for it only; the redirect target goes through production
        # validation and must be rejected before any request to it.
        original = safe_fetch.validate_and_resolve

        def validate(url, resolver=None, allow_private=False):
            if "169.254.169.254" in url:
                return original(url, resolver=resolver, allow_private=False)
            return original(url, resolver=resolver, allow_private=True)

        with patch.object(safe_fetch, "validate_and_resolve", validate):
            with self.assertRaises(safe_fetch.UnsafeUrlError):
                safe_fetch.fetch(f"{self.base}/redir-private", timeout=5)
        self.assertEqual(self.hits, ["/redir-private"])

    def test_redirect_chain_revalidates_each_hop(self):
        calls = []

        def fake_request_once(url, headers, timeout, max_bytes, deadline,
                              resolver=None, allow_private=False, truncate_body=False):
            calls.append(url)
            # Production validation for every hop after the first.
            if len(calls) > 1:
                safe_fetch.validate_and_resolve(url)
            return 302, {"location": "http://10.0.0.5/secret"}, b""

        with patch.object(safe_fetch, "_request_once", fake_request_once):
            with self.assertRaises(safe_fetch.UnsafeUrlError):
                safe_fetch.fetch("https://cdn.example/image.jpg", timeout=5)
        self.assertEqual(len(calls), 2)

    def test_size_cap_and_gzip_cap(self):
        with self.assertRaises(safe_fetch.FetchError):
            safe_fetch.fetch(f"{self.base}/big", timeout=5,
                             max_bytes=10000, allow_private=True)
        with self.assertRaises(safe_fetch.FetchError):
            safe_fetch.fetch(f"{self.base}/gzip-bomb", timeout=5,
                             max_bytes=10000, allow_private=True)

    def test_fetch_and_fetch_to_file(self):
        response = safe_fetch.fetch(f"{self.base}/redir-ok", timeout=5,
                                    allow_private=True)
        self.assertEqual(response.status, 200)
        self.assertTrue(response.body.startswith(b"\xff\xd8\xff"))
        with tempfile.TemporaryDirectory() as td:
            out = Path(td) / "out.jpg"
            safe_fetch.fetch_to_file(
                f"{self.base}/image.jpg", str(out), timeout=5,
                max_bytes=100000, allow_private=True,
                allowed_content_types=lambda ct: ct.startswith("image/"))
            self.assertTrue(out.read_bytes().startswith(b"\xff\xd8\xff"))
            with self.assertRaises(safe_fetch.FetchError):
                safe_fetch.fetch_to_file(
                    f"{self.base}/html", str(out), timeout=5,
                    max_bytes=100000, allow_private=True,
                    allowed_content_types=lambda ct: ct.startswith("image/"))

    def test_probe_truncates(self):
        status, headers, head = safe_fetch.probe(
            f"{self.base}/big", timeout=5, allow_private=True)
        self.assertEqual(status, 200)
        self.assertEqual(len(head), 4096)
        self.assertEqual(headers.get("content-type"), "image/jpeg")


if __name__ == "__main__":
    unittest.main()
