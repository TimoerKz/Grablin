# Grablin 2.0 validation — 10 December 2026

## Build and package
Built from the release source using the Command Line Tools, targeting arm64 and macOS 14. Signed with the existing local Snap Dev certificate. The MIT license is bundled in Contents/Resources/LICENSE. This is not an Apple Developer ID signature and the app is not notarized.

## Functional checks
32 isolated checks passed using the actual source with a generated image containing three lines of sample text. The temporary test executable did not start the normal app delegate or capture the desktop.

- E and 5 select Quick markup; T selects Text.
- Text and Quick markup toolbar and extra-panel bounds stay inside a 1200 x 800 display at all four corners and for a full-display selection.
- Quick markup draws an arrow, supports undo/redo, and captures the selected size. Exported pixels contain the annotation at the expected position.
- Apple Vision recognises the generated text, including an order number.
- Text mode returns edited text to its copy callback.
- Switching Line breaks preserves edited text. This check initially failed; the data-loss bug was fixed and the full set passed again.

The new build was installed locally. Opening the capture overlay and selecting Text with T worked. A broader live desktop test was stopped because unrelated personal content was visible. No desktop image from that test is published.

## Remaining manual checks
These are not claimed as passed:

- Fresh downloaded installation and Gatekeeper/Screen Recording prompts on another Mac.
- End-to-end paste into another application with this exact 2.0 build.
- Quick markup at physical screen edges and on a second display; geometry checks do not replace device testing.
- OCR selection resize/move, all text-editing cases, and all annotation tools through the live UI.
- Global shortcuts after restart, all preview timings/pinning/dragging, history deletion, autosave, and start at login.

The screenshots in the README are older editor screenshots; they are labelled as version 1.8.
