# RCO-EFX1000

**Real-time audio effects · Rico / RicoSerigrafia**

Experimental browser-based effects processor inspired by the Pioneer EFX-1000 workflow. Independent project, not an official Pioneer product.

**Current MASTER: TEST004G – FAST BPM / Silent Router TEST002B (2026-12-05).**

[Open GitHub Pages](https://serigrafiamdp-web.github.io/RCO-EFX1000/) · [Download complete MASTER for Windows](https://github.com/serigrafiamdp-web/RCO-EFX1000/archive/refs/heads/main.zip) · [Download Silent Router only](RCO-SILENT-ROUTER-TEST002B.zip)

## Features

| Feature | What it does |
| --- | --- |
| Beat Effects | Tempo-synchronized effects with beat divisions from 1/8 to 8/1, manual time, depth, character and mix. |
| Digital Jog Break | Expressive real-time effects controlled by a virtual jog wheel with inertia. |
| Frequency selection | LOW, MID and HI controls select the bands for beat processing. |
| Fast AUTO BPM | Progressive tempo estimation, provisional readout, lock and refinement; octave correction (½, 1×, 2×) and RE-SCAN BPM. |
| TAP / MIDI BPM | Manual tempo or external MIDI clock reception, with clock offset control. |
| Audio capture | Browser tab, supported application/window audio or selected hardware input. |
| Silent Router | Optional Windows helper routes the original application output to an existing silent destination to avoid duplicate monitoring. |
| Local lifecycle | Automatic pairing, audio restoration and helper/server shutdown on page close; watchdog covers lost sessions. |
| Classic UI | Fullscreen hardware-inspired panel, side controls and hideable audio/MIDI diagnostics. |

## Quick start

### Online – GitHub Pages

Open the [web app](https://serigrafiamdp-web.github.io/RCO-EFX1000/) in current Chrome or Edge. Choose CONNECT TAB AUDIO, CONNECT APP AUDIO or CONNECT AUDIO INPUT, grant permissions and select the source. Choose an effect, enable its lever and adjust MIX/DEPTH. Start at low output level and use headphones with microphones to avoid feedback. DISCONNECT stops capture.

### Local MASTER – Windows 10/11

1. Download the complete MASTER ZIP above and extract all files into a new folder.
2. Run START_RCO_LOCAL.bat. No separate server is required.
3. The effects page opens and the local router links automatically. Its auxiliary interface is used to configure application routing.
4. Close the effects page when finished. The local helper is designed to restore the original audio route and release its server and process. The watchdog attempts cleanup after 100 seconds without app heartbeat (120 seconds if the page never starts).
5. START_RCO_DEBUG.bat is available for troubleshooting.

### Optional Silent Router with the online app

Download and extract the helper ZIP; run START_ROUTER.bat. Enable AUTO SILENT ROUTING, copy the portable's WEB LINK CODE and click CONNECT ROUTER. Use CONNECT APP AUDIO, share the application window with audio, select the same application and an existing silent output in the helper, then CONFIRM WEB ROUTE. The helper does not install drivers or process sound. DISCONNECT restores the route. In this **manual online mode**, use EXIT / RESTORE to close the portable; automatic process shutdown is implemented for the local launch mode. Browser support for application audio and loopback access varies.

## Tempo and MIDI

AUTO listens to captured audio. FAST LOCK supplies an early estimate and LOCKED refines it. Half/double tempo ambiguity is possible, especially with reggae/dub; use ½ BPM or 2× BPM to correct the pulse, or RE-SCAN BPM to restart estimation. TAP and MIDI are independent of AUTO correction.

Select CONNECT MIDI, grant Web MIDI access, choose an input (e.g. LoopMIDI receiving clock from Renoise), set MIDI RECEIVE and adjust CLOCK OFFSET as needed. MIDI TRANSMIT, MIDI START output and full external control are not implemented in this MASTER.

## Architecture and repository layout

- index.html — self-contained web interface, audio DSP, BPM detector, MIDI receive and router client.
- START_RCO_LOCAL.bat / Start-RCO.ps1 — local entry point and server/helper lifecycle.
- START_RCO_DEBUG.bat — visible troubleshooting entry point.
- RCO-SILENT-ROUTER-TEST002B/ — Windows PowerShell and C# helper source.
- RCO-SILENT-ROUTER-TEST002B.zip — downloadable portable used by the web UI.
- LEEME-LOCAL.txt — concise local instructions.
- [docs/USO.md](docs/USO.md) — Spanish usage, recovery and test checklist.
- [CHANGELOG.md](CHANGELOG.md) — release history and known limitations.

The browser processes captured audio; the helper runs locally and changes the application output after user confirmation. The bridge uses loopback and a pairing code; do not share that code or expose the bridge to the network.

## Status and roadmap

Experimental MASTER, not a production-certified hardware replacement. Local TEST004G was reported improved after the startup/shutdown fix. Full Windows regression, varied real-music BPM accuracy, frequency isolation, clipping and bypass gain still need verification. Next: validate lifecycle, improve tempo stability and DSP behavior, then extend MIDI compatibility.

No new DSP changes were introduced between the tested TEST004G package and this publication.

## Credits

Rico / RicoSerigrafia. Inspired by the EFX-1000 style and workflow. Product names are used for reference. No additional license is asserted for existing artwork or third-party material.
