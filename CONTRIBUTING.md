# Contributing

Thank you for looking at Glid. Pull requests are welcome.

## Before you start

- **Open an issue first** for anything bigger than a small fix, so we can agree on it before you spend time. Glid handles
  people's money, so changes to keys, backup, sending, the lock or the fee logic are reviewed slowly and carefully, and some will
  be declined even when they work.
- Read [`CLAUDE.md`](CLAUDE.md) for how the code is built (sizes come from `UISettings`, how screens and flows are put together)
  and [`docs/KEY-HANDLING.md`](docs/KEY-HANDLING.md) for how keys, money and data are handled. Wallet maths needs a test (`GlidTests`).
- Make sure the app builds and the tests pass. The mock data (`.mock`) must keep working.

## What your contribution is licensed under

The code is under [`LICENSE`](LICENSE) (Creative Commons Attribution-NonCommercial 4.0), and Stud London Ltd, which publishes
Glid, needs to be able to ship it in the app. So **by opening a pull request you confirm that:**

1. the work is your own, or you have the right to submit it; and
2. you keep your copyright, and you give Stud London Ltd a perpetual, worldwide, irrevocable, royalty-free licence to use, change,
   distribute and sublicense your contribution as part of Glid, including commercially and in App Store builds; and
3. your contribution is also available to everyone else under `LICENSE`.

There is no agreement to sign: this paragraph is all of it.

## Security problems

Please report them privately to **hello@stud.house** and don't post them in a public issue. Say what you found, how to reproduce it, and
what you think it could do; you will get an answer, and credit if you want it once it is fixed.

The "Glid" name and logo are not covered by the licence: forks must use another name and logo.
