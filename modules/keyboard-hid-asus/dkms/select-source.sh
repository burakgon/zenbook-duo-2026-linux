#!/bin/sh
# Copy the hid-asus source matching the target kernel series into the build root.
# A series newer than the newest source builds from that one.
case "$1" in
7.2.*) v=7.2 ;;
7.3.*) v=7.3 ;;
*) v=7.4 ;;
esac
cp "src/$v/hid-asus.c" "src/$v/hid-ids.h" .
