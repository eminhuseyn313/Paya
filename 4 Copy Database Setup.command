#!/bin/bash
# Double-click me. Copies the safe database SQL and opens the Supabase SQL page.
cd "$(dirname "$0")" || exit 1
REF="bpvvodmhgdrfjxvdjjqu"
if [ ! -f supabase/safe_setup.sql ]; then echo "Run '1 Update Paya' first."; read -n 1 -s -r -p "Press any key"; exit 1; fi
pbcopy < supabase/safe_setup.sql
open "https://supabase.com/dashboard/project/$REF/sql/new"
cat <<'T'

DONE: the database SQL is copied.
In the Supabase page that just opened:
  1. Click in the big white box.
  2. Press Cmd+V (paste).
  3. Click the green RUN button (bottom right).
  4. You should see "Success. No rows returned".
If you see a red error, take a screenshot and send it to Claude.
T
read -n 1 -s -r -p "Press any key to close"
