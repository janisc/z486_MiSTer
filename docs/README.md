# Documents

The [README](../README.md) is for users: what the fork does and what to set. These documents
have the rest.

| Document | What is in it |
|---|---|
| [DISPLAYS.md](DISPLAYS.md) | VGA monitors, HDMI, 15 kHz TVs, direct video and scalers in detail; which modes a CRT cannot show |
| [HOW_IT_WORKS.md](HOW_IT_WORKS.md) | The design of the video output, and what the fork changes in the MiSTer framework |
| [DOT_CLOCK.md](DOT_CLOCK.md) | The real pixel clock: the PLL, its reconfiguration, the measurements and the lessons |
| [PICTURE_POSITION.md](PICTURE_POSITION.md) | Where the picture sits against the sync, and how releases 17 and 18 corrected it |
| [GUS.md](GUS.md) | The Gravis UltraSound: using it, how it is hosted, how to put it into the stock core |
| [AUDIO_BOOST.md](AUDIO_BOOST.md) | Why Audio Boost made games quieter, and the fix |
| [TESTING.md](TESTING.md) | How a release is tested, what the tests turned up in games, the record of each release |
| [../tests/programs/README.md](../tests/programs/README.md) | The DOS test programs: what each one shows |
| [../builds/BUILDS.md](../builds/BUILDS.md) | The lab notebook: every build with its commit, timing and test notes |
| [../CHANGELOG.md](../CHANGELOG.md) | What each release changed |

Branches: `native-vga` carries the fork and `main` tracks upstream. `db` holds nothing but the
MiSTer Downloader's database of the fork and its ini file. Experiments live on `exp/*`
branches; the pixel clock's development history is `exp/dot-clock-master`.
