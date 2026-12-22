"""Test cases for asm-calculator.

Each case is a dict with:
    input   text piped to the program's stdin
    stdout  expected stdout (compared exactly)
    exit    expected process exit code

Milestone 2 only exercises input/echo and operator validation. Expected values
for the arithmetic milestones are computed with Python integers so that the
tests are independent from the assembly implementation.
"""

PROMPTS = (
    "First integer: "
    "Operator (+ - * /): "
    "Second integer: "
)
BAD_OP_STDOUT = "First integer: Operator (+ - * /): error: invalid operator\n"


def echo(a, op, b):
    """Case where the program echoes the parsed expression (milestone 2)."""
    return {
        "input": f"{a}\n{op}\n{b}\n",
        "stdout": f"{PROMPTS}You entered: {a} {op} {b}\n",
        "exit": 0,
    }


def bad_operator(op):
    """Case where the operator is rejected before the second integer is read."""
    return {"input": f"1\n{op}\n2\n", "stdout": BAD_OP_STDOUT, "exit": 3}


CASES = [
    echo(7, "*", 3),
    echo(0, "+", 0),
    echo(-5, "-", 12),
    echo(2147483647, "/", 1),
    echo(-2147483648, "+", 1),
    echo(42, "*", -7),
    bad_operator("%"),
    bad_operator("x"),
]
