# Development

Nix provides every tool. Xcode is not needed.

```sh
nix develop    # shell with swift, swiftformat, swiftlint, task
task check     # test, format check, lint
task format    # format the code
nix build      # build ./result/bin/orchard
```
