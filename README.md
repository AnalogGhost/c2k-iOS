# Starting Line — 5K & 10K Runs

Starting Line was previously called C2K.

A free, open-source running trainer for iOS 17+. No account, no subscription, no ads.

## Programs

| Program | Weeks | For |
|---------|-------|-----|
| 5K Starter | 3 | Absolute beginners who find Beginner to 5K Week 1 too hard |
| Beginner to 5K | 9 | Complete beginners |
| Beginner to 10K | 14 | Continues from Beginner to 5K |
| Bridge to 10K | 6 | Beginner to 5K graduates not ready to jump to Beginner to 10K |
| One Hour Runner | 13 | Running 30 → 60 minutes continuously |
| 5K Improver | 8 | Runners who can already complete 5K |

## Features

- Voice coaching announces every interval
- Tones mode — chimes instead of speech for interval changes and countdowns, for users who prefer not to hear a voice
- Optional GPS distance and pace tracking
- Workout history with streak tracking
- Background audio — screen can stay off during workouts

## Requirements

- Xcode 15+
- iOS 17+ device or simulator
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) to generate the Xcode project

## Building

```sh
brew install xcodegen
xcodegen generate
open CtoK.xcodeproj
```

Set your development team in Xcode under Signing & Capabilities, then build and run.

## Releasing

App Store builds, store copy, and screenshots are automated with
[fastlane](https://fastlane.tools). See [RELEASING.md](RELEASING.md).

## Support

Starting Line is free, with no ads or tracking. If it's useful to you, you can [sponsor its development on GitHub](https://github.com/sponsors/AnalogGhost).

## License

Copyright (C) 2026 Mathew Brown

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

See [LICENSE](LICENSE) for the full text.
