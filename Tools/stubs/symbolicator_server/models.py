"""Stand-in data types. See the package docstring."""
from dataclasses import dataclass, field
from typing import Optional


@dataclass
class FunctionSymbol:
    start: int = 0
    end: int = 0
    name: Optional[str] = None


@dataclass
class FoundCacheFunctions:
    functions: dict = field(default_factory=dict)
