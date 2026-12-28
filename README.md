# Phone Time-Study & Line-Balancer

A free, offline Flutter phone app that does a time study and balances a line. Time each work element of each station across cycles with a lap stopwatch, or type readings from a paper form. The app then works out the average station times, takt time against demand, the bottleneck station, the balance efficiency and a line-balance chart. Studies are saved on the phone.

Part of **[Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/)**, the catalog of open-source tools for micro and small businesses in India and the Philippines (catalog entry MSME-404).

## What it does

- **Studies.** Each study is one line: its stations in line order, and the work elements at each station. The number of operators working a station's whole job in parallel is part of each station. An element done once every N units (for example "fetch a box of screws") carries its frequency.
- **Stopwatch capture.** Continuous timing at one station. *Start* as the first element begins, then one big *Done: element* button each time an element ends. After the last element the next cycle begins. *Undo last tap* gives the time back to the element it was taken from, and *Skip* passes an element that was not done this cycle. Each lap is saved the moment it is tapped. The watch is Dart's monotonic `Stopwatch`, so changing the phone's clock does not affect it.
- **Typed readings.** Seconds (`12.4`) or minutes:seconds (`1:05.3`), to the millisecond.
- **Checking the readings.** Each element shows its count, average, range and time per unit. A reading further than 30% (changeable) from the element's median is **flagged**. It still counts until a person excludes it **with a reason**, and an excluded reading stays visible, struck through. The app works out how many readings the spread needs for ±5% at 95% confidence and asks for more when there are too few.
- **Demand and takt.** Period length, planned stops and units needed, all for one named period, with the formula shown with its numbers.
- **Balance.** Bottleneck station(s), every station over takt, the margin to takt, balance efficiency and delay, units the bottleneck allows in the period, and the fewest operators the work needs. A bar chart shows the time per unit at each station with takt drawn across it.

## Who it's for

Supervisors, line leaders and IE staff in small factories who run manual or assembly lines and want to cut cycle time or re-balance work between stations.

## The named rules it implements

No statute or regulation governs a time study; the catalog entry lists the regulation as "None". The app uses standard work-study and line-balancing definitions:

| Rule | Where | Source (checked 29 Dec 2026) |
| --- | --- | --- |
| Takt time = available production time ÷ customer demand. Here available time = period − planned stops | `Takt` in `lib/domain/analysis.dart` | Lean Enterprise Institute, Lean Lexicon, "takt time": https://www.lean.org/lexicon-terms/takt-time/ |
| Minimum stations = sum of task times ÷ takt, rounded up ("Fewest operators") | `LineResult.minOperators` | eCampusOntario, *Operations Management*, line balancing: https://ecampusontario.pressbooks.pub/opsmgmt/?p=1689 ; University of West Bohemia, "Assembly Line Balancing": https://home.zcu.cz/~preuss/UPPK/DS-install/HTMLfiles/BALANCE.HTM |
| Balance efficiency = work content ÷ (workers × the longest station time), balance delay = 1 − efficiency (Groover's E<sub>b</sub> = T<sub>wc</sub> ÷ (w × T<sub>s</sub>)). **This app divides by the bottleneck time, not by takt.** The two sources in the row above divide by the desired cycle time (takt) instead, which gives a different figure for the same line (82.2% in place of 94.3% for a 94.30 s line of 4 operators with a 25.00 s bottleneck and 28.67 s takt). The app prints its formula with its numbers next to the figure | `LineResult.efficiencyPermille` | Lecture deck after M. P. Groover, *Automation, Production Systems, and Computer-Integrated Manufacturing*, manual assembly lines: https://www.slideshare.net/VADLAJAGADEESHWARAAC/manual-assembly-lines (the textbook itself was not read) |
| Readings needed for ±5% accuracy at 95% confidence: N′ = (40·√(n·Σx² − (Σx)²) ÷ Σx)² | `ElementStats.cyclesNeeded` | EMU IENG 301 lecture notes, ch. 20 (work measurement): https://staff.emu.edu.tr/orhankorhan/Documents/courses/ieng301-mane301/Lecture-Notes/spring2019-2020/CH20.pdf ; worked example: https://cronometras-blog.pages.dev/en/blog/number-of-observations-required-in-industrial-time-study |
| With parallel operators at a station, efficiency uses operators on the line in place of stations, and the bottleneck is the longest time per unit per operator | `LineResult` | This tool's own extension of the rule above |
| Flag a reading more than 30% from its element's median | `ElementStats.flaggedIds`, `AppData.defaultFlagPercent` | **This tool's own prompt**, not a standard. It is user-editable and changes no figure |
| At least 5 readings before an element is called "enough", whatever the formula says | `minReadingsToJudge` | **This tool's own floor**, not a standard |
| Element averages rounded half up to 1 ms; display to 0.01 s; efficiency rounded down to 0.1%; capacity rounded down, minimum operators rounded up; verdicts on exact integers | `lib/domain/numbers.dart`, `analysis.dart` | This tool's own conventions, each tested |

The searches did not reach the ILO's *Introduction to Work Study* text itself. The EMU notes (slide "Number of Cycles to be Timed", read by the reviewer on 29 Dec 2026) give the 40 formula for 5% precision but state no confidence level; the 95% comes from the worked-example page.

## Install and run

Flutter 3.44 or newer. The repository has no platform folders; generate them once:

```sh
flutter create --platforms=android,ios .
flutter pub get
flutter run            # on a connected phone or emulator

flutter test           # timing, averaging, takt, balance, storage and every screen at 390×844 and text scale 1.3
flutter analyze
```

The one dependency besides Flutter is `shared_preferences`, which keeps the studies in the app's own storage on the phone.

## How it is put together

- `lib/domain/`: pure Dart, no Flutter imports (enforced by `test/domain_purity_test.dart`). `numbers.dart` handles parsing and display, `study.dart` the model and strict JSON, `analysis.dart` all the arithmetic, `lap_session.dart` the stopwatch logic with no clock of its own, and `edits.dart` every change as a pure function.
- `lib/data/`: one JSON document in `shared_preferences`. A missing document opens empty. An empty, cut-off or unreadable one is **refused**: the app shows it can be copied out and set aside (kept under a side key, not deleted). A change reaches memory only after the phone has stored it.
- `lib/ui/`: Material 3 screens for the studies list, a study (Line and Balance tabs), demand, station, stopwatch and About.
- `docs/`: the GitHub Pages explainer with the worked example.

## Scope and accuracy

- **Observed times only.** No performance rating and no allowances for rest, personal needs or delays are applied, so these are **not standard times**. Do not use them to set piece rates, wages or individual targets. The app says this next to every "within takt" verdict.
- It does not assign elements to stations, does not know precedence between elements, and does not propose a layout. "Fewest operators" assumes the work could be split perfectly.
- Takt, the bottleneck and the balance are only as good as the readings. Flagged readings and elements short of readings are listed under "Before you rely on this" on the Balance tab. No balance is shown until every element of every station has at least one reading that counts.
- The stopwatch does not keep the screen awake. If the app is closed mid-cycle, laps already tapped are kept and the element in progress is lost.
- **Data and privacy.** Everything stays in the app's storage on one phone. There is no account, server, sync, backup or network call. Anyone who can unlock the phone can open the studies; the stored document holds only line, station and element names and times. Operator names are not asked for. A user who types one into a station name stores it on the phone.

## License

MIT. See [LICENSE](LICENSE).
