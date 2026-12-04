"""Mint and verify one repository-scoped runner configuration."""

import argparse
import base64
import http.client
import json
import os
import socket
import subprocess
import sys
import urllib.request
import uuid

ORIGIN = "https://api.github.com"
REPO = "/repos/project-alpha-rsps/server"
RUNNERS = REPO + "/actions/runners"
MINT = RUNNERS + "/generate-jitconfig"
LABEL = "project-alpha-rsps-console"
MARKER = "/etc/systemd/system/project-alpha-console-runner.service"
PREFLIGHT = "JIT mint refused: console, arguments, authentication or repository check failed."
FAILED = "JIT mint failed. Confirm the runner list in repository settings before minting again."
ERRORS = (ValueError, OSError, TypeError, KeyError, subprocess.SubprocessError,
          http.client.HTTPException, RecursionError)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise ValueError


def require(condition):
    if not condition:
        raise ValueError


def object_pairs(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs))
    return result


def decode(data):
    result = json.loads(data, object_pairs_hook=object_pairs)
    require(isinstance(result, dict))
    return result


def auth_token():
    env = {key: value for key, value in os.environ.items()
           if key not in {"GH_TOKEN", "GITHUB_TOKEN", "GH_ENTERPRISE_TOKEN",
                          "GITHUB_ENTERPRISE_TOKEN", "GH_DEBUG"}}
    return subprocess.run(
        ["gh", "auth", "token", "--hostname", "github.com"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, check=True,
        timeout=10, env=env,
    ).stdout.strip().decode("ascii")


def request(opener, token, method, path, status, body=None):
    req = urllib.request.Request(
        ORIGIN + path, method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={"Authorization": "Bearer " + token,
                 "Accept": "application/vnd.github+json",
                 "Content-Type": "application/json"},
    )
    with opener.open(req, timeout=10) as response:
        require(response.status == status)
        if status == 204:
            return None
        limit = 1024 * 1024
        data = response.read(limit + 1)
        require(len(data) <= limit)
        return decode(data), response.headers


def positive_id(value):
    return type(value) is int and value > 0


def cleanup(api, runner_id, name):
    if runner_id is None:
        matches = []
        for page in range(1, 21):
            result, headers = api("GET", f"{RUNNERS}?per_page=100&page={page}", 200)
            records = result["runners"]
            require(isinstance(records, list) and all(isinstance(r, dict) for r in records))
            matches.extend(r.get("id") for r in records if r.get("name") == name)
            if 'rel="next"' not in headers.get("Link", ""):
                break
        else:
            return
        if len(matches) != 1 or not positive_id(matches[0]):
            return
        runner_id = matches[0]
    api("DELETE", f"{RUNNERS}/{runner_id}", 204)


def verify(record, runner_id, name):
    require(positive_id(record["id"]) and record["id"] == runner_id)
    require(record["name"] == name)
    labels = record["labels"]
    require(isinstance(labels, list) and len(labels) == 1)
    require(labels[0]["name"] == LABEL and labels[0]["type"] == "custom")
    require(record.get("ephemeral", True) is True)


def main(argv=None, *, opener=None, get_token=auth_token,
         hostname=socket.gethostname, exists=os.path.lexists, isatty=os.isatty,
         new_name=lambda: "project-alpha-console-" + uuid.uuid4().hex):
    try:
        require(hostname().split(".", 1)[0].casefold() != "console" and not exists(MARKER))
        parser = Parser(allow_abbrev=False)
        parser.add_argument("--runner-group-id", required=True, type=int)
        group = parser.parse_args(argv).runner_group_id
        require(positive_id(group))
        require(not isatty(1))
        token = get_token()
        require(token and all(33 <= ord(c) <= 126 for c in token))
        if opener is None:
            opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())

        def api(method, path, status, body=None):
            return request(opener, token, method, path, status, body)

        repo, _ = api("GET", REPO, 200)
        require(positive_id(repo.get("id")) and repo["id"] == 1207177553)
        name = new_name()
    except ERRORS:
        print(PREFLIGHT, file=sys.stderr)
        return 1

    runner_id = None
    try:
        minted, _ = api("POST", MINT, 201, {"name": name, "runner_group_id": group,
                                           "labels": [LABEL], "work_folder": "_work"})
        runner = minted["runner"]
        require(isinstance(runner, dict) and positive_id(runner.get("id")))
        runner_id = runner["id"]
        verify(runner, runner_id, name)
        proof, _ = api("GET", f"{RUNNERS}/{runner_id}", 200)
        verify(proof, runner_id, name)
        returned_group = runner.get("runner_group_id", proof.get("runner_group_id"))
        require(positive_id(returned_group) and returned_group == group)
        encoded = minted["encoded_jit_config"]
        require(isinstance(encoded, str) and 0 < len(encoded) <= 65536)
        state = decode(base64.b64decode(encoded, validate=True))
        settings = decode(base64.b64decode(state[".runner"], validate=True))
        require([value for key, value in settings.items() if key.casefold() == "agentname"] == [name])
        sys.stdout.write(encoded)
        sys.stdout.flush()
    except Exception:
        try:
            cleanup(api, runner_id, name)
        except Exception:
            pass
        print(FAILED, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
