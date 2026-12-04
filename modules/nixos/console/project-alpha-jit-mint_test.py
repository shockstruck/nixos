import base64
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import unittest
from unittest.mock import Mock

spec = importlib.util.spec_from_file_location("mint", Path(__file__).with_name("project-alpha-jit-mint.py"))
mint = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mint)
NAME = "project-alpha-console-fixture"
RECORD = dict(id=123, name=NAME, labels=[dict(name=mint.LABEL, type="custom")])
PROOF = dict(RECORD, runner_group_id=42)
REPO = (200, dict(id=1207177553))
GET = ("GET", mint.REPO)
POST = ("POST", mint.MINT)
RUNNER = f"{mint.RUNNERS}/123"
LIST = ("GET", f"{mint.RUNNERS}?per_page=100&page=1")
DELETE = ("DELETE", RUNNER)


def encode(value):
    return base64.b64encode(json.dumps(value).encode()).decode()


PAYLOAD = encode({".runner": encode({"AGENTname": NAME, "AgentId": 999})})


class Response(io.BytesIO):
    def __init__(self, status, body, headers=None):
        super().__init__(json.dumps(body).encode())
        self.status = status
        self.headers = headers or {}


class MintTests(unittest.TestCase):
    def run_mint(self, responses, requests, error=None, **overrides):
        calls = []
        responses = iter(responses)

        def open_request(req, timeout):
            self.assertTrue(req.full_url.startswith("https://api.github.com/"))
            self.assertEqual(req.get_header("Authorization"), "Bearer fixture")
            path = req.selector
            calls.append((req.method, path))
            if req.method == "POST":
                self.assertEqual(json.loads(req.data), dict(name=NAME, runner_group_id=42,
                                                             labels=[mint.LABEL], work_folder="_work"))
            result = next(responses)
            if isinstance(result, Exception):
                raise result
            return Response(*result)

        stdout, stderr = io.StringIO(), io.StringIO()
        argv = overrides.pop("argv", ["--runner-group-id", "42"])
        options = dict(opener=Mock(open=open_request), hostname=lambda: "desktop",
                       exists=lambda _: False, isatty=lambda _: False,
                       new_name=lambda: NAME, get_token=lambda: "fixture")
        options.update(overrides)
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            code = mint.main(argv, **options)
        self.assertEqual(calls, requests)
        self.assertEqual(code, int(error is not None))
        self.assertEqual(stdout.getvalue(), "" if error else PAYLOAD)
        self.assertEqual(stderr.getvalue(), error + "\n" if error else "")

    def test_success(self):
        for record in (RECORD, PROOF):
            self.run_mint([REPO, (201, dict(runner=record, encoded_jit_config=PAYLOAD)),
                           (200, PROOF)], [GET, POST, ("GET", RUNNER)])

    def test_preflight(self):
        for result in ((200, dict(id=1)), (403, {}), (302, {}), TimeoutError()):
            with self.subTest(result=result):
                self.run_mint([result], [GET], mint.PREFLIGHT)
        token = Mock(side_effect=OSError)
        self.run_mint([], [], mint.PREFLIGHT, get_token=token)
        token.assert_called_once()
        token.reset_mock()
        for options in (dict(hostname=lambda: "CoNsOlE.local"), dict(exists=lambda _: True),
                        dict(argv=[]), dict(argv=["--runner-group-id", "bad"])):
            self.run_mint([], [], mint.PREFLIGHT, get_token=token, **options)
        token.assert_not_called()
        self.assertIsNone(mint.NoRedirect().redirect_request(None, None, 302, "", {}, "https://example.org"))

    def test_terminal_refusal(self):
        token = Mock()
        isatty = Mock(return_value=True)
        self.run_mint([], [], mint.PREFLIGHT, get_token=token, isatty=isatty)
        token.assert_not_called()
        isatty.assert_called_once_with(1)

    def test_known_id_cleanup(self):
        good = dict(runner=RECORD, encoded_jit_config=PAYLOAD)
        for proof, payload in [((404, {}), PAYLOAD), (TimeoutError(), PAYLOAD),
                               ((200, dict(PROOF, id=1)), PAYLOAD),
                               ((200, dict(PROOF, name="other")), PAYLOAD),
                               ((200, dict(PROOF, labels=[])), PAYLOAD),
                               ((200, RECORD), PAYLOAD),
                               ((200, dict(PROOF, runner_group_id=43)), PAYLOAD),
                               ((200, dict(PROOF, ephemeral=False)), PAYLOAD),
                               ((200, PROOF), "%%%"),
                               ((200, PROOF), encode({".runner": encode({"aGeNTname": "other"})}))]:
            with self.subTest(proof=proof, payload=payload):
                self.run_mint([REPO, (201, dict(good, encoded_jit_config=payload)), proof, (204, {})],
                              [GET, POST, ("GET", RUNNER), DELETE], mint.FAILED)
        for labels in (RECORD["labels"] * 2, [dict(name=mint.LABEL, type="read-only")]):
            self.run_mint([REPO, (201, dict(good, runner=dict(RECORD, labels=labels))), (500, {})],
                          [GET, POST, DELETE], mint.FAILED)

        self.run_mint([REPO, (201, dict(good, runner=dict(PROOF, runner_group_id=43))),
                       (200, PROOF), (204, {})], [GET, POST, ("GET", RUNNER), DELETE], mint.FAILED)

    def test_unexpected_post_mint_failure(self):
        self.run_mint([REPO, (201, dict(runner=RECORD, encoded_jit_config=PAYLOAD)),
                       RuntimeError("unexpected proof error"), (204, {})],
                      [GET, POST, ("GET", RUNNER), DELETE], mint.FAILED)

    def test_unknown_id_cleanup(self):
        for result in (TimeoutError(), ConnectionError(), (500, {}), (302, {}), (201, {})):
            self.run_mint([REPO, result, (200, dict(runners=[RECORD])), (204, {})],
                          [GET, POST, LIST, DELETE], mint.FAILED)
        for lookup in ((200, dict(runners=[dict(RECORD, name=NAME + "-other")])),
                       (200, dict(runners=[RECORD, dict(RECORD, id=124)])), (503, {}), TimeoutError()):
            self.run_mint([REPO, TimeoutError(), lookup], [GET, POST, LIST], mint.FAILED)
        self.run_mint([REPO, TimeoutError(), (200, dict(runners=[]), {"Link": '<ignored>; rel="next"'}),
                       (200, dict(runners=[RECORD])), (204, {})],
                      [GET, POST, LIST, ("GET", f"{mint.RUNNERS}?per_page=100&page=2"), DELETE], mint.FAILED)


if __name__ == "__main__":
    unittest.main()
