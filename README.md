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

Not here yet: the iPhone target itself (`App/`, a `project.yml` for XcodeGen), which is built
where Xcode is. The inner screen's size in points is as one source gives it (669 by 951), and
is to be checked in a simulator.
