#!/bin/bash
# Double-click me. I set up the Paya AI server (Supabase). See release_prep/06_server_setup_plain.md
cd "$(dirname "$0")" || exit 1
if [ ! -f tools/Deploy_Paya_Server.command ]; then
  echo "I cannot find tools/Deploy_Paya_Server.command here."
  echo "Double-click '1 Update Paya' first, then try again."
  read -n 1 -s -r -p "Press any key to close"; exit 1
fi
chmod +x tools/Deploy_Paya_Server.command
exec bash tools/Deploy_Paya_Server.command
