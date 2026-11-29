"""A keyring backend over a passage store, so sqlit can save passwords in a pod.

Entries are ordinary passage ones: `passage show sqlit/<connection>`. Reading
needs the age identity, which libexec/sqlit unlocks once, before the TUI owns
the terminal, and hands over in TWENTYY_AGE_IDENTITY. Writing needs only the
public recipients. Nothing decrypted touches a disk.
"""

import os
import subprocess
from pathlib import Path
from urllib.parse import quote

from keyring.backend import KeyringBackend
from keyring.errors import PasswordDeleteError, PasswordSetError

AGE = "@age@"


class Keyring(KeyringBackend):
    priority = 9

    @property
    def _store(self):
        return Path(os.environ.get("PASSAGE_DIR", Path.home() / ".passage/store"))

    def _file(self, service, username):
        return self._store / quote(service, safe="") / (quote(username, safe="") + ".age")

    def get_password(self, service, username):
        identity = os.environ.get("TWENTYY_AGE_IDENTITY")
        path = self._file(service, username)
        if not identity or not path.exists():
            return None
        r = subprocess.run([AGE, "-d", "-i", "-", str(path)], input=identity.encode(), capture_output=True)
        if r.returncode:
            return None
        return r.stdout.decode().rstrip("\n")

    def set_password(self, service, username, password):
        recipients = self._store / ".age-recipients"
        if not recipients.exists():
            raise PasswordSetError("no passage store yet: run `twentyy passage-init`")
        path = self._file(service, username)
        path.parent.mkdir(parents=True, exist_ok=True)
        r = subprocess.run([AGE, "-e", "-R", str(recipients), "-o", str(path)], input=password.encode(), capture_output=True)
        if r.returncode:
            raise PasswordSetError(r.stderr.decode().strip())

    def delete_password(self, service, username):
        try:
            self._file(service, username).unlink()
        except FileNotFoundError as e:
            raise PasswordDeleteError("not found") from e
