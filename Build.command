#!/bin/bash
# Double-click in Finder: builds Grablin and starts it.
cd "$(dirname "$0")" || exit 1
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Command Line Tools are missing. Starting the Apple installer..."
  xcode-select --install
  echo "When the installation is finished, double-click Build.command again."
  exit 1
fi
if bash build.sh > build.log 2>&1; then
  cat build.log
  if ! codesign -d -r- Grablin.app 2>&1 | grep -q "certificate leaf"; then
    echo "Not signed with Snap Dev; the app in Applications is left unchanged." | tee -a build.log
    exit 1
  fi
  pkill -x Grablin
  pkill -x Snap
  sleep 1
  rm -rf /Applications/Snap.app /Applications/Grablin.app
  ditto Grablin.app /Applications/Grablin.app && open /Applications/Grablin.app && echo "INSTALL OK" | tee -a build.log
else
  cat build.log
  echo "Build failed. The output is saved in build.log."
  exit 1
fi
