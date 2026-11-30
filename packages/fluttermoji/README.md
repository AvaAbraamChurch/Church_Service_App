# fluttermoji (vendored)

Copy of [fluttermoji 1.0.2](https://pub.dev/packages/fluttermoji) (MIT, see
LICENSE) with one change: `FluttermojiCustomizer(hiddenOptions: …)` hides
options from the picker grid **without** renumbering them, so avatars saved
before keep rendering the same. The church app uses it to hide the hijab.
