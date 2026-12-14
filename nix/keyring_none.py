# sqlit's keyring: keeps nothing, so a password is asked for each time.
# priority > 0, or sqlit calls it unavailable and warns at every start.
from keyring.backend import KeyringBackend


class Keyring(KeyringBackend):
    priority = 1

    def get_password(self, service, username):
        return None

    def set_password(self, service, password, username):
        pass

    def delete_password(self, service, username):
        pass
