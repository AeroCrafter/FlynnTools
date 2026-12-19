"""Stand-in exceptions. See the package docstring."""


class ServerError(Exception):
    """Remote symbol lookup is not part of FlynnTools."""


class ServerUnreachableError(ServerError):
    pass


class IncompatibleServerError(ServerError):
    pass
