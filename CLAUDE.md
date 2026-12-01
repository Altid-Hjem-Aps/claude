# This repo

The Altid team rules (RULES.md), the team's skills, and the installer that puts them in every teammate's home folder.
See README.md for what the installer does.

- RULES.md lands in every teammate's agent context. Keep it short, plain English, no bold, no em-dashes, no arrow symbols.
- install.sh and install.ps1 behave the same, and so do the two hook scripts in hooks/. Change them together.
- After changing an installer or a hook, run `tests/install_test.sh`. It uses a fake home and stubbed agent CLIs.
  Never run an installer against your real home to test it.
