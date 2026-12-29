# Security policy

## Reporting a vulnerability

Use **Security → Report a vulnerability** on the project's GitHub page.
If that option is missing, open an issue asking for a private reporting
channel. Keep the details private until a maintainer provides one.

Include the revision, operating system, tool versions, impact and the
smallest example that reproduces the problem. Remove credentials, private
paths and proprietary sources. Please avoid public reproduction steps or
pull requests while a report is under review.

## Scope

During pre-release development, fixes target the latest commit on `main`.

Only run `verify` on projects you trust. It executes project code with
your user privileges. Separate workspaces do not contain hostile code.
Use a dedicated private `SANGULUM_BUILD_HOME` outside all checkouts and
Git metadata. Before creating state, `verify` checks the project's
checkout, its Git directory and the common Git directory shared by
linked worktrees. It preserves spaces, tabs and literal `gitdir: ` text
in those paths.

See the [verification setup](docs/cli.md#verify) for required tools and paths.
