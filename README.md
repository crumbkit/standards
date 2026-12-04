# standards

This repository holds what crumbkit's language standards share:
[rust-standards](https://github.com/crumbkit/rust-standards),
[typescript-standards](https://github.com/crumbkit/typescript-standards) and
[swift-standards](https://github.com/crumbkit/swift-standards).

Each rule in a language standard belongs to one concern group, such as the
language version a project pins. This repository will hold the shared list
of concern-group ids and titles, and a script that each standard's CI runs
to check that every rule names a group from that list. Tools that report on
rules can then show a concern across every language.

The repository is a draft. Nothing here is versioned or tagged yet.

## Licence

Licensed under either of [Apache License, Version 2.0](LICENSE-APACHE) or
[MIT license](LICENSE-MIT), at your option.
