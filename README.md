# The app

Conversations with an agent that works in a machine of the conversation's own, on a phone:
the list of them, each one with what was said and done, and a pane that says what is going
on without reading it (what the agent is at, its plan, the jobs it sent in to Viridian, what
it did). One column on a narrow screen, with the pane as a strip above the composer that
opens over it; the conversation beside its pane on a wide one, which is an iPhone Duo opened
(`Width.wide`).

`Sources/ViridianKit` is all of it but the few lines that make it an app on an iPhone, and
builds for the Mac too, so that it can be compiled, tested and looked at where there is no
Xcode:

```sh
cd ios
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk   # the newest SDK's @State needs Xcode's plugins
swift test --sdk $sdk
swift run --sdk $sdk ViridianMac --snapshot looks           # draws the screens at a Duo's sizes, with made-up data
```

`looks/` has what that drew last. The drawings are of the content as it is laid out: what
only a running app has (scrolling, the keyboard, a sheet) is not in them.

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
which it is installed on a phone: this folder is meant to be a repository of its own (the app
asks the service over HTTPS and needs nothing else of the platform's code). The build is not
signed on the machine that makes it: Apple signs it for the team when it is sent, by an App
Store Connect key the repository holds as secrets (the file's first lines name them). Before
the first build the app has to exist in App Store Connect under its identifier, which only a
person can do.

Not shown yet: that it builds for an iPhone at all. There is no iPhone SDK on the machine it
was written on, so what only an iPhone build compiles (a few lines under `#if os(iOS)`, and
`App/`) has been read and not compiled, and the build's steps have not run. The inner
screen's size in points is as one source gives it (669 by 951), and is to be checked on the
phone.
