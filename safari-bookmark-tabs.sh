#!/bin/bash
# Creates a dated Safari bookmark folder containing all currently open tabs.

python3 - << 'PYEOF'
import subprocess, plistlib, uuid, os, sys
from datetime import datetime

# Get open tabs via AppleScript (tab/URL only — no bookmark API calls)
result = subprocess.run(['osascript', '-e', '''
tell application "Safari"
    set output to ""
    repeat with w in windows
        try
            repeat with t in tabs of w
                try
                    set output to output & (URL of t) & "|" & (name of t) & linefeed
                on error
                end try
            end repeat
        on error
        end try
    end repeat
    return output
end tell
'''], capture_output=True, text=True)

if result.returncode != 0:
    print("Error: Could not read Safari tabs.", file=sys.stderr)
    print("Grant Terminal automation access in System Settings → Privacy & Security → Automation.", file=sys.stderr)
    sys.exit(1)

tabs = []
for line in result.stdout.strip().splitlines():
    if '|' in line:
        url, _, title = line.partition('|')
        url = url.strip()
        title = title.strip()
        if url:
            tabs.append({'url': url, 'title': title or url})

if not tabs:
    print("No open tabs found.")
    sys.exit(0)

# Build the new bookmark folder
folder_name = datetime.now().strftime('%Y%m%d')

new_folder = {
    'Title': folder_name,
    'WebBookmarkType': 'WebBookmarkTypeList',
    'WebBookmarkUUID': str(uuid.uuid4()).upper(),
    'Children': [
        {
            'URLString': tab['url'],
            'URIDictionary': {'title': tab['title']},
            'WebBookmarkType': 'WebBookmarkTypeLeaf',
            'WebBookmarkUUID': str(uuid.uuid4()).upper(),
        }
        for tab in tabs
    ],
}

# Read Safari's Bookmarks.plist
bookmarks_path = os.path.expanduser('~/Library/Safari/Bookmarks.plist')
with open(bookmarks_path, 'rb') as f:
    bookmarks = plistlib.load(f)

# Find the BookmarksMenu node and append the new folder there
def find_node(node, title):
    for child in node.get('Children', []):
        if child.get('Title') == title:
            return child
        found = find_node(child, title)
        if found:
            return found
    return None

target = find_node(bookmarks, 'BookmarksMenu') or bookmarks
target.setdefault('Children', []).append(new_folder)

# Write back as binary plist (Safari's native format)
with open(bookmarks_path, 'wb') as f:
    plistlib.dump(bookmarks, f, fmt=plistlib.FMT_BINARY)

print(f"Created bookmark folder '{folder_name}' with {len(tabs)} tab(s).")
print("Restart Safari or switch to another app and back if the folder doesn't appear immediately.")
PYEOF
