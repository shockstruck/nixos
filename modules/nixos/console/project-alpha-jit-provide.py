"""Serve one credential to the system service manager on demand."""

import os
import re
import signal
import socket
import stat
import struct
import subprocess
import sys

LIMIT = 65536
FAILED = "JIT provider refused or failed to serve a credential."


def start_runner():
    subprocess.run(["systemctl", "start", "--no-block", "project-alpha-console-runner.service"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True, timeout=10)


def peer_uid(peer):
    return struct.unpack("3i", peer.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, 12))[1]


def system_manager(peer, uid_lookup):
    if uid_lookup(peer) != 0:
        return False
    address = peer.getpeername()
    if isinstance(address, str):
        address = os.fsencode(address)
    # LoadCredential= connects from the unit executor's abstract socket.
    return re.fullmatch(rb"\0[0-9a-f]+/unit/project-alpha-console-runner\.service/jit", address) is not None


def trusted_path(path):
    # Reject writable ancestors and symlinks before binding or unlinking.
    parent = os.path.dirname(path)
    while parent:
        info = os.stat(parent, follow_symlinks=False)
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != 0 or info.st_mode & 0o022:
            raise ValueError
        next_parent = os.path.dirname(parent)
        if next_parent == parent:
            break
        parent = next_parent


def provide(path, source, *, start=start_runner, euid=os.geteuid,
            uid_lookup=peer_uid, check_path=trusted_path, timeout=60):
    if euid() != 0:
        raise ValueError
    old_mask = os.umask(0o077)
    bound = False
    try:
        payload = source.read(LIMIT + 1)
        if not payload or len(payload) > LIMIT or any(not 32 <= byte <= 126 for byte in payload):
            raise ValueError
        check_path(path)
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as listener:
            listener.bind(path)  # Fails atomically if the pathname already exists.
            bound = True
            if os.geteuid() == 0:
                os.chown(path, 0, 0)
            os.chmod(path, 0o600)
            listener.listen(1)
            listener.settimeout(timeout)
            start()
            peer, _ = listener.accept()
            with peer:
                listener.close()
                if not system_manager(peer, uid_lookup):
                    raise ValueError
                peer.settimeout(timeout)
                peer.sendall(payload)
                peer.shutdown(socket.SHUT_WR)
    finally:
        try:
            if bound:
                os.unlink(path)
        finally:
            os.umask(old_mask)


def main(path, source, **kwargs):
    try:
        provide(path, source, **kwargs)
    except (OSError, ValueError, subprocess.SubprocessError, KeyboardInterrupt):
        print(FAILED, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    def terminate(signum, frame):
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, terminate)
    signal.signal(signal.SIGHUP, terminate)
    sys.exit(main(sys.argv[1], sys.stdin.buffer))
