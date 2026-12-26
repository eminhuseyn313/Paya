#!/bin/bash
# Double-click me. Copies the SQL that gives Pro to everyone signed up so far (you = admin) and opens Supabase.
cd "$(dirname "$0")" || exit 1
REF="bpvvodmhgdrfjxvdjjqu"
if [ ! -f supabase/give_pro_to_testers.sql ]; then echo "Run '1 Update Paya' first."; read -n 1 -s -r -p "Press any key"; exit 1; fi
pbcopy < supabase/give_pro_to_testers.sql
open "https://supabase.com/dashboard/project/$REF/sql/new"
cat <<'T'

DONE: the SQL is copied.
In the Supabase page that just opened:
  1. Click in the big white box.
  2. Press Cmd+V (paste).
  3. Click the green RUN button (bottom right).
  4. You should see a list of emails with "pro" or "admin".
Then open Paya on each phone once (it reads the role when it starts).
If you see a red error, take a screenshot and send it to Claude.
T
read -n 1 -s -r -p "Press any key to close"
