---
name: behavior
description: "Finish a behavior spec from the accepted plan, asking only about gaps."
---

# Behavior

This optional pass keeps the accepted plan fixed. It asks a single open question per gap.
The spec keeps these answers separate from the accepted plan.

## Slots

| Slot | Holds | Impact | Lands in |
| --- | --- | --- | --- |
| example | Observable acceptance criteria | 3 | Intent |
| failure | An important failure and the expected response | 2 | Intent |
| excluded | A boundary on this release | 2 | Intent |
| check | A check command or manual verification | 3 | Intent |

## When a slot is Clear

- **example**: An accepted Scenario or the person describes an action with an observable result.
- **failure**: Someone names a failure and what the user should see instead.
- **excluded**: Someone names the behavior to leave out of the release.
- **check**: Someone provides a command or a manual check a reviewer can perform.
