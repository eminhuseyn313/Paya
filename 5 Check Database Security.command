#!/bin/bash
# Double-click me. READ-ONLY check: shows which tables are not protected. Changes nothing.
cd "$(dirname "$0")" || exit 1
REF="bpvvodmhgdrfjxvdjjqu"
if [ ! -f supabase/check_security.sql ]; then echo "Run '1 Update Paya' first."; read -n 1 -s -r -p "Press any key"; exit 1; fi
pbcopy < supabase/check_security.sql
open "https://supabase.com/dashboard/project/$REF/sql/new"
cat <<'T'

DONE: the check is copied. It only READS. It changes nothing.
In the Supabase page that just opened:
  1. Click in the big white box.
  2. Press Cmd+V (paste).
  3. Click the green RUN button (bottom right).
  4. Take a screenshot of the table at the bottom. Send it to Claude.
Claude will tell you what is open and prepare the fix. Nothing is changed until you say go.
T
read -n 1 -s -r -p "Press any key to close"
