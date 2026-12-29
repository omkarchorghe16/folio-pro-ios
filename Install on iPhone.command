#!/bin/bash
# Double-click in Finder: builds the latest app in this folder and installs it on your iPhone over Wi-Fi.
bash "$(dirname "$0")/scripts/install-on-iphone.sh"
echo
read -n 1 -s -r -p "Press any key to close."
