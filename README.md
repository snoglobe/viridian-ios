# The app

Conversations with an agent that works in a machine of the conversation's own, on a phone:
the list of them, each one with what was said and done, and a pane that says what is going on
without reading it (what the agent is at, its plan, the jobs it sent in to Viridian, what it
has used, what it did).

It is laid out as Apple's Human Interface Guidelines have it for iPhone and for iPhone Duo
(the pages on designing for iPhone Duo, layout, materials and split views, as they stood in
December 2026):

- **By size class, never by a width or a device.** Where the width is compact (any iPhone, a
  Duo's outer display) there is one thing at a time: the conversations, then one of them, with
  its pane as a sheet. Where it is regular (a Duo opened) the three are side by side: the
  conversations, the one that is open, and its pane. Each of the two at the sides is folded
  away and brought back by its owner (the system's own button for the conversations, and one
  button in the conversation's bar for the pane, which shows it and puts it away), and stays
  as they left it the next time. Its owner asked for that, with T3 Code on a Duo as the
  example: the list beside the open conversation.
- **The pane is on the whole of the navigation and in none of it.** An inspector in a
  navigation stack, or in a split view's column, lies under that one's bar: it begins lower as
  the bar grows (an empty band over it while the conversation is at its top), and a title or
  a toolbar said in it goes to that bar (the conversation was called "Progress", and had two
  buttons alike). So beside the conversation it is a plain list with no bar, title or button
  of its own, on the split view; and where there is no room beside it, it is a sheet of its
  own, with its title and the button that closes it in the sheet's own bar. The one button
  that shows it is a column's sign where it is a column and an information sign where it is a
  sheet. All of that was found on the phone, on 2026-12-10.
- **The conversations are grouped by how they stand** (a machine awake, asleep, closed), each
  group folded away or not, and searched.
- **With the system's own containers**: a navigation split view, an inspector for the pane,
  lists, toolbars. They collapse and expand between the two displays, make room for the fold,
  and put their buttons in the strip at the side where a Duo has them there. Nothing in the
  app says where a bar is, and each toolbar item has a title and a symbol; what is seldom
  wanted (closing a conversation, signing out) is the system's overflow's to hold.
- **Controls float, in glass; what is read lies on the system's fills.** The composer is glass
  over the conversation, which scrolls under it, and holds what is typed and the button that
  sends it and nothing else: how the conversation stands is under its title and in its pane.
  The conversation's rows and the pane's are content, and are not glass. One colour of the
  app's own, used sparingly. A sheet has one background at every height.
- **Plain words.** What the app says is short and what any app would say ("Idle", "Stopped",
  "Out of credit…"): no captions that explain, and no telling of what a machine did. Its owner
  asked for that after the build of 2026-12-09.
- **A column of text keeps to a width that reads well**, in the middle of what room there is.

## A job is a graph

A job the agent sends in is shown as a graph, without anybody asking for it: in the
conversation where it was sent in, and in the pane. It is the kind of graph the service's own
picture of a job is, drawn as the rest of the app is (the system's colours and the app's one
accent; its owner asked for the kind of picture, and not for the website's look): across, the
rounds, from the code as it was sent in; up, the score, with better always up. From what a
round began with, a line goes to each of its agents' versions, a dot placed at its score; the
thick line is what was kept, round by round. A round under way is a column with nothing in it
yet, and a job with more rounds than fit is scrolled, its newest in view.

A dot that is tapped opens its agent in a sheet: its score against its round's baseline and
how it ended, and then one of two, **Diff** (what it changed, file by file) and **Trace**
(what it was asked, said and did, in the rows a conversation is shown in, a page at a time).
The round's other agents are a row of buttons at its top. The sheet rests half-way up with the
conversation still in reach, so another dot can be tapped without closing it.

As the pages on charts and on sheets have it (read 2026-12-09):

- **A line over the graph says what it comes to** (the score it began from and the best so
  far, how many rounds, how many agents), so nothing has to be read off it.
- **The whole graph takes a touch** and gives it to the nearest dot: dots are too small to
  aim at. Of dots that lie on one another the kept one has it, and the others are reached
  from the sheet.
- **Not by colour alone**: the version that was kept is larger, one with no score (or one far
  below the rest, which would press every other score into one line) is hollow, at the floor.
  In a diff, what was added and removed keeps its sign.
- **To VoiceOver** each dot is an element of its own, said as its round, its agent, its score
  and its round's baseline, and never as its colour; the graph has an audio graph (the kept
  line as one series, the agents' scores as another); the rounds' names under it are not said.

It asks the service for `GET /v1/jobs/{id}/rounds` when a round has ended and for
`GET /v1/jobs/{id}/rounds/{round}/agents/{agent}` when a dot is tapped. A round from before
the service kept its agents to be drawn has no dots: its kept line is drawn all the same.

## What is left

Not done yet of what those pages say: an arrangement view (iOS 27.1) for the conversation and
its pane, which divides at the fold where an inspector may not. It is left until its result can
be looked at on the phone, since nothing here can show it.

`Sources/ViridianKit` is all of it but the few lines that make it an app on an iPhone, and
builds for the Mac too, so that it can be compiled, tested and looked at where there is no
Xcode:

```sh
cd ios
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk   # the newest SDK's @State needs Xcode's plugins
swift test --sdk $sdk
swift run --sdk $sdk ViridianMac --snapshot looks           # draws the screens at a Duo's sizes, with made-up data
```

`looks/` has what that drew last: the app's own screens, in windows that are never shown and
drawn from there, at a Duo's sizes, and the sheet an agent is read in (`agent-diff`,
`agent-trace`). What a Mac cannot show is what only an iPhone does: where
a Duo puts its bars, glass over what moves under it, a split view folded into one column, the
keyboard. So the drawings are for the structure and the content, and the phone is for the rest.

Signing in is one of three: as on the website (the app asks to be let in, opens the
website's page for that, and its user lets it in there, signed in with Google, GitHub or
a mailed code as they are used to), with a code that is mailed, or with a key of an
account's.

## On a Mac

The same app runs on a Mac: `Sources/ViridianMac` is the few lines that make it one there, and
`Mac/make_app.sh` builds it for release and puts it together as `Viridian.app` (and a zip of
it) with the command line tools alone. It is signed by nobody, so on a Mac other than the one
it was built on its owner has to say once that it may run (System Settings, Privacy &
Security, Open Anyway). It needs macOS 26, and is built for the Mac it is built on: Apple
silicon here. Through TestFlight, signed, as the iPhone app is: not done yet.

## On an iPhone

`App/` is the few lines that make it an app, its icon and its colour; `project.yml` says the
rest (its identifier `ch.viridianresear.app`, its version, which ways up it turns), and
XcodeGen makes the Xcode project from that, which is why no project file is kept:

```sh
xcodegen generate                                           # needs no Xcode; building what it makes does
swift run --sdk $sdk ViridianMac --icon App/Assets.xcassets/AppIcon.appiconset/icon-1024.png   # the icon, drawn again
```

`.github/workflows/testflight.yml` builds it where Xcode is and sends it to TestFlight, from
which it is installed on a phone. This folder is a repository of its own for that
(`snoglobe/viridian-ios`, public, since GitHub gives a private one of a personal account no
Mac machine): the app asks the service over HTTPS and needs nothing else of the platform's
code. The build is not signed on the machine that makes it: Apple signs it for the team when
it is sent, by an App Store Connect key the repository holds as secrets (the file's first
lines name them). A push builds and sends; a change to this file, to the drawings or to the
build's own description does not.

It was built for the first time on 2026-12-09, with Xcode 27.1: the tests, the project, the
archive and the upload all went through at the first run, Apple took the build as valid, and
it was installed from TestFlight the same hour. What only an iPhone build compiles (a few
lines under `#if os(iOS)`, and `App/`) had been read and not compiled until then. The inner
screen's size in points is as one source gives it (669 by 951), and is to be checked on the
phone.
