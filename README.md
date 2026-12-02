# CS iOS AVPlayer probe

Tiny public iOS Simulator app that plays the live Crazy Sounds "yeet" clip through AVPlayer in three ways:

1. Remote `.../audio` (no file extension)
2. Remote `.../audio.m4a`
3. The same bytes saved as a local `file://…/id.m4a` (the path the Crazy Sounds app now uses)

It logs `readyToPlay` and `playing` for each case. Simulator audio may be inaudible; status events are the evidence.

This repository is public so GitHub Actions `macos-latest` minutes stay on the free public-repo tier. It contains no secrets and is not the Crazy Sounds app.

## Crazy Sounds app simulator run

A second workflow, `crazysounds-sim.yml`, installs a prebuilt EAS iOS *simulator* artifact from a URL you pass as a `workflow_dispatch` input. The Crazy Sounds source and secrets are not in this repository.
