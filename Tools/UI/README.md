# Simulator UI checks

Run `python3 Tools/UI/make_test_project.py` from the repository. The generated `/tmp/SnaptaUIQA/SnaptaUIQA.xcodeproj` uses the current production sources with the separate bundle ID `com.snapta.uiqa`. It does not edit the production project or use the regular app's storage.

Use an existing booted iPhone simulator UDID:

```
xcodebuild -project /tmp/SnaptaUIQA/SnaptaUIQA.xcodeproj \
  -scheme SnaptaUIQA -destination 'platform=iOS Simulator,id=<UDID>' \
  -derivedDataPath /tmp/SnaptaUIQABuild -resultBundlePath /tmp/SnaptaUIQA.xcresult \
  CURRENT_PROJECT_VERSION=<unique-run-number> CODE_SIGNING_ALLOWED=NO test
```

`Tests/UI/SnaptaUITests.swift` exercises actual SwiftUI controls and Apple speech completion callbacks. The photo flow expects an image in the simulator library. For a controlled fixture, `xcrun simctl addmedia <UDID> Snapta/Assets.xcassets/AppIcon.appiconset/AppIcon.png` adds Snapta's existing artwork. Choose a QA simulator with only test photos. The test saves one temporary card and immediately undoes that save; other saved data is retained. The game test uses the starter deck when fewer than two personal cards exist. For reproducible fresh-install checks, remove **only the QA bundle** or use a dedicated simulator; never erase a user's normal app or simulator as part of these checks.

Increment the run number between builds. If Xcode runs a stale test runner, stop the run and reinstall only `com.snapta.uiqa.uitests.xctrunner`. The checked-in app project needs no XCTest target additions.

See [the review](../../docs/ui-review/children-10-12.md) for results and limitations. `audit_copy.py` inventories all fixed strings, including folded details/errors; it does not measure simultaneously visible copy or child usability.

## Visible-copy comparison

See [the 36-state comparison](../../docs/ui-copy-comparison/README.md). `CopyReviewTests` uses the debug-only QA host and preserves before/after screenshots; `compare_visible_copy.py` counts the reviewed visible inventory, while `verify_copy_integrity.py` protects models, resources, important notices and typography. `create_copy_baseline.py` reconstructs the frozen UI baseline.
