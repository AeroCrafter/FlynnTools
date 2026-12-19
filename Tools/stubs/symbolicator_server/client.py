"""Stand-in client. See the package docstring."""
from .exceptions import ServerUnreachableError


class SymbolicatorClient:
    def __init__(self, *args, **kwargs):
        raise ServerUnreachableError("Remote symbol lookup is not included in FlynnTools.")
