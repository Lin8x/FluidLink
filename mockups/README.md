# Mockups

Clickable HTML prototypes, made and approved before the real screens are built. Each folder has
`index.html`, its stylesheet, `app.js` and `mockup.json` (link, status, approval, sources, notes).

| Mockup | Status | What it covers |
| --- | --- | --- |
| [`app/`](app/) | approved, built in 0.1.0 | The whole FluidLink app on the computer and the Android phone (`lib/ui/`) |
| [`connections/`](connections/) | approved, being built | Linking devices, connecting away from home, linked devices, connection test and security |
| [`screen-sharing/`](screen-sharing/) | approved, being built | Showing and controlling the phone's screen without developer options |
| [`both-ways/`](both-ways/) | approved, being built | Seeing and controlling a computer from the phone, and what each device lets the other do |

Process: make the mockup, publish it as a Claude Artifact, iterate with Dan until approved, record
the approval in `mockup.json`, then build the real screens and list them under `sources`.
