# base

| ID | Rule | Check | Group |
| --- | --- | --- | --- |
| BASE-1 | Every crate builds without warnings. | `cargo build` | build |
| BASE-2 | The test runner never retries a failed test. | nextest | flakiness |
