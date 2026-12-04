# base

A table without an ID column is not read.

| Step | Command |
| --- | --- |
| lint | `make lint` |

## lint

| ID | Rule | Check | Group |
| --- | --- | --- | --- |
| BASE-1 | Every crate builds without warnings. | `cargo build` | build |
| BASE-2 | The test runner never retries a failed test. | nextest | `testing` |
