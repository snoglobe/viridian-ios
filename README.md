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
  its pane as a sheet and a line over the composer that says what the pane would. Where it is
  regular (a Duo opened) the three are side by side: the conversations, the one that is open,
  and its pane. Each of the two at the sides is folded away and brought back by its owner (the
  system's own button for the conversations, a button on the pane itself and one among the
  toolbar's for the pane), and stays as they left it the next time. Its owner asked for that,
  with T3 Code on a Duo as the example: the list beside the open conversation.
- **The conversations are grouped by how they stand** (a machine awake, asleep, closed), each
  group folded away or not, and searched.
- **With the system's own containers**: a navigation split view, an inspector for the pane,
  lists, toolbars. They collapse and expand between the two displays, make room for the fold,
  and put their buttons in the strip at the side where a Duo has them there. Nothing in the
  app says where a bar is, and each toolbar item has a title and a symbol; what is seldom
  wanted (closing a conversation, signing out) is the system's overflow's to hold.
- **Controls float, in glass; what is read lies on the system's fills.** The composer and the
  line over it are glass over the conversation, which scrolls under them; the conversation's
  rows and the pane's are content, and are not. One colour of the app's own, used sparingly.
- **A column of text keeps to a width that reads well**, in the middle of what room there is.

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
drawn from there, at a Duo's sizes. What a Mac cannot show is what only an iPhone does: where
a Duo puts its bars, glass over what moves under it, a split view folded into one column, the
keyboard. So the drawings are for the structure and the content, and the phone is for the rest.

Signing in is one of three: as on the website (the app asks to be let in, opens the
website's page for that, and its user lets it in there, signed in with Google, GitHub or
a mailed code as they are used to), with a code that is mailed, or with a key of an
account's.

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
