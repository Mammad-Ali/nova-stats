#!/bin/bash
# prints the feed the app reads to find updates:
# tool/appcast.sh <version> <build> <address of the zip> '<what sign_update printed>'
set -euo pipefail
version="$1" build="$2" zip="$3" signature="$4"
page="https://github.com/Mammad-Ali/nova-stats"

if [[ "$signature" != *sparkle:edSignature=* || "$signature" != *length=* ]]; then
  echo "that's not a signature: $signature" >&2
  exit 1
fi

cat <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Nova Stats</title>
    <link>$page</link>
    <item>
      <title>Nova Stats $version</title>
      <link>$page/releases/tag/v$version</link>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <enclosure url="$zip" $signature type="application/octet-stream"/>
    </item>
  </channel>
</rss>
XML
