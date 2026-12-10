# bidama-kuden

kuden (口伝): oral teaching — skills as typed context for a headless model

kuden (口伝): a blue bidama: oral teaching — skills as typed context for a headless model: index by description, select by the task envelope, disclose body then references under a token budget, record what loaded

## Use

In a project's Bluefile:

```
source("bidama-kuden", "github:pleme-io/bidama-kuden", "bidamas")
```

Then run `blue lock .` and load it from a `.b` file:

```
use("kuden", ...)
```

## Develop

```
nix flake check
BLUE_PATH=bidamas blue test bidamas/kuden/kuden.b
```

`nix flake update blue` takes a new blue.

## Regenerate

The locks and the catalogue are generated, never edited:

```
blue lock . bidamas/*/
nix flake lock
nix run .#regen
```

`bidamas/`, `heni/`, `gen/test-beside.baseline`, `Bluefile.lock` and `flake.lock` belong to this repository; every other file is rendered by repo-forge from this repository's `(defrepo bidama-kuden ...)` row in pleme-io/repo-forge `repos.lisp`; `repo-forge check --catalog repos.lisp --only bidama-kuden` says where it drifted.

## History

Split from pleme-io/blue's `bidamas/kuden` with its history.
