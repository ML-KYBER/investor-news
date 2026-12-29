# How to take part

The repository is here to be read. [The licence](LICENSE) does not allow the code to be reused, and pull requests are not taken in. Reports are welcome.

## Reporting a fault

Open an issue and say:

- what you did, and on which screen
- what happened, and what you expected
- the commit, the version of iOS, and whether demo data was on

A wrong sentence is worth reporting too. Give the company, the day and the text, and what the source says. An error in these pages counts as a fault.

A weakness that could harm someone does not belong in an open issue. [The security page](.github/SECURITY.md) says where it goes.

An outlet, a company or anyone else who would rather not be shown here can say so in an issue, and it is taken out.

## How the code is written

For anyone who reads it:

- **Folders follow the tabs.** A screen, the rules behind it and the store it reads from lie together. What two tabs use goes to `Shared`. See [architecture](docs/architecture.md#folders).
- **Rules lie apart from screens.** A rule that can be wrong goes in a file without a view, so that it can be tested on a Mac. See [testing](docs/testing.md#how-it-is-built).
- **The main actor is the default.** Work that takes time says in the code that it leaves it. See [the decision](docs/decisions/main-actor-by-default.md).
- **No packages.** See [the decision](docs/decisions/no-packages.md).
- **No comments in the code.** Names and small functions say what it does. The reasons are in [the decisions](docs/decisions/README.md).
- **English in the code, Danish beside it.** Every text on a screen has both, and a test looks for the ones that do not. See [localisation](docs/localisation.md).
- **A sample is marked, and nothing is invented about a real company.** See [demo data](docs/demo-data.md).

## The checks

```sh
scripts/check.sh           # files, links and pictures, then the tests
scripts/check.sh --quick   # without the tests
scripts/check.sh --build   # with a build of the app as well
```

`scripts/hygiene.py` looks for long dashes and dots used as dividers in the pages, files that do not belong in a repository, files over 4 MB, and links, anchors and picture paths that lead nowhere. It needs Python 3 and nothing else.

On GitHub the first check runs on every push, and the tests run when code has changed. The build is started by hand, because a Mac there is slow and costs more.
