"""Test cases for asm-calculator.

Each case is a dict with:
    input   text piped to the program's stdin
    stdout  expected stdout (compared exactly)
    exit    expected process exit code

Expected values are computed here in Python, independently from the assembly
implementation. Arithmetic uses 32-bit signed (two's complement) semantics:
overflowing results are errors, division truncates toward zero.
"""

INT_MIN = -(2**31)
INT_MAX = 2**31 - 1

PROMPTS = (
    "First integer: "
    "Operator (+ - * /): "
    "Second integer: "
)
ERR_OVERFLOW = "error: signed overflow\n"
ERR_BAD_OP = "error: invalid operator\n"


def fits_int32(value):
    return INT_MIN <= value <= INT_MAX


def ok(a, op, b, result):
    """A case that computes `result` and exits 0."""
    return {
        "input": f"{a}\n{op}\n{b}\n",
        "stdout": PROMPTS + f"{result}\n",
        "exit": 0,
    }


def overflow(a, op, b):
    """A case whose true result does not fit in 32 bits."""
    return {
        "input": f"{a}\n{op}\n{b}\n",
        "stdout": PROMPTS + ERR_OVERFLOW,
        "exit": 1,
    }


def add_sub(a, op, b):
    """Expected result for + and - computed with Python integers."""
    if op == "+":
        result = a + b
    elif op == "-":
        result = a - b
    else:
        raise ValueError(op)
    return ok(a, op, b, result) if fits_int32(result) else overflow(a, op, b)


def bad_operator(op):
    """The operator is rejected right after it is read."""
    return {
        "input": f"1\n{op}\n2\n",
        "stdout": "First integer: Operator (+ - * /): " + ERR_BAD_OP,
        "exit": 3,
    }


CASES = [
    # addition: normal, signs, zero
    add_sub(7, "+", 3),
    add_sub(-5, "+", 12),
    add_sub(1, "+", -1),
    add_sub(0, "+", 0),
    # subtraction: normal, signs, zero
    add_sub(5, "-", 10),
    add_sub(-5, "-", 12),
    add_sub(-2147483648, "-", -2147483648),
    # boundaries and overflow
    add_sub(2147483647, "+", 0),
    add_sub(-2147483648, "+", 0),
    add_sub(2147483647, "+", 1),
    add_sub(-2147483648, "+", -1),
    add_sub(2147483647, "-", -1),
    add_sub(-2147483648, "-", 1),
    # invalid operators
    bad_operator("%"),
    bad_operator("x"),
]
