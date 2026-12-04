import contextlib
import importlib.util
import io
import os
from pathlib import Path
import socket
import stat
import tempfile
import unittest
import uuid

spec = importlib.util.spec_from_file_location("provide", Path(__file__).with_name("project-alpha-jit-provide.py"))
provider = importlib.util.module_from_spec(spec)
spec.loader.exec_module(provider)


class ProviderTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = os.path.join(directory.name, "jit")

    def run_provider(self, payload, expected, **options):
        defaults = dict(euid=lambda: 0, check_path=lambda _: None, timeout=0.05,
                        uid_lookup=lambda _: 0,
                        start=lambda: None)
        defaults.update(options)
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr):
            self.assertEqual(provider.main(self.path, io.BytesIO(payload), **defaults), expected)
        self.assertEqual(stderr.getvalue(), provider.FAILED + "\n" if expected else "")

    def test_rejection_without_start(self):
        for payload in (b"", b"a" * (provider.LIMIT + 1), b"a\n", b"\xff"):
            self.run_provider(payload, 1, start=lambda: self.fail("started runner"))
            self.assertFalse(os.path.lexists(self.path))
        self.run_provider(b"abc", 1, euid=lambda: 123, start=lambda: self.fail("started runner"))

    def socket_client(self):
        client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.addCleanup(client.close)
        client.settimeout(1)
        return client

    def test_single_serve(self):
        client = self.socket_client()
        client.bind(f"\0{uuid.uuid4().hex}/unit/project-alpha-console-runner.service/jit".encode())
        second = self.socket_client()

        def start():
            self.assertEqual(stat.S_IMODE(os.stat(self.path).st_mode), 0o600)
            client.connect(self.path)

        self.run_provider(b"encoded-fixture", 0, start=start)
        with client.makefile("rb") as received:
            self.assertEqual(received.read(), b"encoded-fixture")
        self.assertFalse(os.path.lexists(self.path))
        with self.assertRaises((FileNotFoundError, ConnectionRefusedError)):
            second.connect(self.path)

    def test_timeout(self):
        self.run_provider(b"abc", 1)
        self.assertFalse(os.path.lexists(self.path))

    def test_peer_rejection(self):
        prefix = f"\0{uuid.uuid4().hex}/unit/"
        for address, uid in (
            (prefix + "other.service/jit", 0),
            (prefix + "project-alpha-console-runner.service/other", 0),
            (prefix.replace("\0", "\0z") + "project-alpha-console-runner.service/jit", 0),
            (self.path + "-client", 0),
            (None, 0),
            (prefix + "project-alpha-console-runner.service/jit", 1000),
        ):
            with self.subTest(address=address, uid=uid), socket.socket(socket.AF_UNIX) as client:
                client.settimeout(1)
                if address is not None:
                    client.bind(address)
                self.run_provider(b"abc", 1, start=lambda: client.connect(self.path),
                                  uid_lookup=lambda _: uid)
                self.assertEqual(client.recv(8), b"")
                self.assertFalse(os.path.lexists(self.path))

    def test_existing_path_preserved(self):
        Path(self.path).write_text("existing")
        self.run_provider(b"abc", 1, start=lambda: self.fail("started runner"))
        self.assertEqual(Path(self.path).read_text(), "existing")


if __name__ == "__main__":
    unittest.main()
