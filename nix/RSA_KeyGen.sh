#!/usr/bin/env bash
#________________________________________________________________________LICENSE
# Copyright (C) 2023-2026 Roy Pfund. All rights reserved.
#
# Permission is hereby granted, free of charge,  to  any  person
# obtaining a copy of this software and associated documentation
# files (the  "Software"),  to  deal  in  the  Software  without
# restriction, including without limitation the rights  to  use,
# copy, modify, merge, publish, distribute,  sublicense,  and/or
# sell copies of the Software, and to permit persons to whom the
# Software is furnished to  do  so,  subject  to  the  following
# conditions:
#
# The above copyright notice and this permission notice shall be
# included  in  all  copies  or  substantial  portions  of   the
# Software.
#
# THE SOFTWARE IS PROVIDED "AS  IS",  WITHOUT  WARRANTY  OF  ANY
# KIND, EXPRESS OR IMPLIED, INCLUDING BUT  NOT  LIMITED  TO  THE
# WARRANTIES  OF  MERCHANTABILITY,  FITNESS  FOR  A   PARTICULAR
# PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS  OR
# COPYRIGHT OWNER(S) BE LIABLE FOR ANY CLAIM, DAMAGES  OR  OTHER
# LIABILITY,  WHETHER  IN  AN  ACTION  OF  CONTRACT,   TORT   OR
# OTHERWISE, ARISING FROM, OUT OF  OR  IN  CONNECTION  WITH  THE
# SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
#_______________________________________________________________________________
ISO_8601=`date -u "+%FT%TZ"` #ISO 8601 Script Start UTC Time
utc=`date -u "+%Y.%m.%dT%H.%M.%SZ"` #UTC Time (filename safe)
owd="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )" #Path to THIS script.
#_______________________________________________________________________________
name="${1:-default}" # Prevents errors if you forget to pass an argument
dirN="$owd/${utc}_Ed25519_Keypair_${name}"
mkdir -p "$dirN" && cd "$dirN"
# 1. Generate Private Key (Ed25519)
openssl genpkey -algorithm Ed25519 -out "${dirN}/${utc}_private_key_${name}.pem"
# 2. Extract Public Key
openssl pkey -in "${dirN}/${utc}_private_key_${name}.pem" -pubout -out "${dirN}/${utc}_public_key_${name}.pem"
ssh-keygen -y -f "${dirN}/${utc}_private_key_${name}.pem" > "${dirN}/${utc}_public_key_${name}.pub"
#_______________________________________________________________________________
cp $owd/RSA_KeyGen.sh ${dirN}/RSA_KeyGen.sh
# echo -en "#!/bin/bash\ mvkeys | bash >" > "${dirN}/mvkeys.sh"
# chmod +x "$owd/RSA_Keypair/mvkeys.sh"
# mvkeys.sh needs to mv the keys into ~/.ssh/ directoryj
# and set the correct permissions for the moved files
# and ssh-add them to the system

# Create mvkeys.sh helper in the key directory
cat > "${dirN}/mvkeys.sh" << 'EOF'
#!/usr/bin/env bash
owd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" #Path to THIS script.

#!/usr/bin/env bash
set -euo pipefail

dest_dir="$HOME/.ssh"
ssh_config="$dest_dir/config"
pigeoncode_file="$owd/pigeoncode.txt"

# Optional CLI arguments:
#   ./mvkeys.sh [ssh_user] [custom_alias]
ssh_user="${1:-}"
custom_alias="${2:-}"
roost_id=""
raw_name=""

# ---------------------------------------------------------------------------
# PARSE IDENTITY: Extract the roost ID and human-readable name from the
# pigeoncode.txt file (which contains something like `--id abc123 --name mybox`).
# These two values uniquely identify the remote host and give us a friendly
# alias to use in SSH config.
# ---------------------------------------------------------------------------
# Parse --id and --name from pigeoncode.txt
if [[ -f "$pigeoncode_file" ]]; then
  code_line="$(tr '\n' ' ' < "$pigeoncode_file")"
  if [[ "$code_line" =~ --id[[:space:]]+([^[:space:]]+) ]]; then
    roost_id="${BASH_REMATCH[1]}"
  fi
  if [[ "$code_line" =~ --name[[:space:]]+([^[:space:]]+) ]]; then
    raw_name="${BASH_REMATCH[1]}"
  fi
fi

if [[ -z "$roost_id" || -z "$raw_name" ]]; then
  echo "Error: Could not parse --id and --name from $pigeoncode_file" >&2
  exit 1
fi

short_id="${roost_id:0:8}"
host_alias="${custom_alias:-${raw_name}-${short_id}}"

# ---------------------------------------------------------------------------
# PREPARE ~/.ssh: Ensure the SSH directory exists with correct permissions
# so that OpenSSH won't reject it later.
# ---------------------------------------------------------------------------
mkdir -p "$dest_dir"
chmod 700 "$dest_dir"

# ---------------------------------------------------------------------------
# LOCATE KEY PAIRS: Find the private and public PEM files in the script's
# own directory. nullglob ensures the arrays are empty (not literal glob
# strings) when no matches exist.
# ---------------------------------------------------------------------------
# Locate private and public PEM keys in the script directory (nullglob avoids literal glob strings)
shopt -s nullglob
priv_files=("$owd"/*_private_key_*.pem)
pub_files=("$owd"/*_public_key_*.pem)
shopt -u nullglob

if (( ${#priv_files[@]} > 1 || ${#pub_files[@]} > 1 )); then
  echo "Error: Multiple key pairs found in $owd. Keep one key pair per directory." >&2
  exit 1
fi

dest_priv=""
dest_pub=""

# ---------------------------------------------------------------------------
# MOVE & NAMESPACE KEYS: Copy the key pair into ~/.ssh, appending the short_id
# to the filename so that multiple roosts never collide. This also makes the
# script idempotent — re-running it won't fail if keys are already moved.
# ---------------------------------------------------------------------------
if (( ${#priv_files[@]} == 1 && ${#pub_files[@]} == 1 )); then
  orig_priv="$(basename "${priv_files[0]}")"
  orig_pub="$(basename "${pub_files[0]}")"

  # Namespace filenames with short_id so multiple hosts never collide in ~/.ssh
  dest_priv="$dest_dir/${orig_priv%.pem}_${short_id}.pem"
  dest_pub="$dest_dir/${orig_pub%.pem}_${short_id}.pem"

  echo "Moving keys into $dest_dir as $(basename "$dest_priv")"
  mv -f "${priv_files[0]}" "$dest_priv"
  mv -f "${pub_files[0]}" "$dest_pub"
  chmod 600 "$dest_priv"
  chmod 644 "$dest_pub"
elif (( ${#priv_files[@]} == 0 && ${#pub_files[@]} == 0 )); then
  # Idempotent fallback if script was already run and keys were already moved
  shopt -s nullglob
  existing_priv=("$dest_dir"/*_private_key_*_"${short_id}".pem)
  existing_pub=("$dest_dir"/*_public_key_*_"${short_id}".pem)
  shopt -u nullglob

  if (( ${#existing_priv[@]} == 1 )); then
    dest_priv="${existing_priv[0]}"
    dest_pub="${existing_pub[0]:-}"
    echo "Keys already moved to $dest_priv; continuing configuration check..."
  else
    echo "Error: No PEM key pair found in $owd or $dest_dir for ID $short_id" >&2
    exit 1
  fi
else
  echo "Error: Mismatched key pair in $owd (found ${#priv_files[@]} private, ${#pub_files[@]} public)." >&2
  exit 1
fi

# ---------------------------------------------------------------------------
# REGISTER ROUTE: Tell the `pigeons` CLI about this roost so it knows how
# to proxy TCP connections to the remote host (used by ProxyCommand below).
# ---------------------------------------------------------------------------
# Register route with Pigeons using the unique host_alias
pigeons add --id "$roost_id" --name "$host_alias"

# ---------------------------------------------------------------------------
# WRITE SSH CONFIG: Insert (or replace) a Host block in ~/.ssh/config that
# ties the alias to the correct identity file and routes traffic through
# `pigeons fly` as a ProxyCommand. The Python heredoc handles deduplication
# so re-running the script doesn't create duplicate blocks.
# ---------------------------------------------------------------------------
# Ensure ~/.ssh/config has a clean, deduplicated Host block
touch "$ssh_config"
chmod 600 "$ssh_config"

python3 - "$ssh_config" "$host_alias" "$roost_id" "$dest_priv" "$ssh_user" <<'PY'
import re
import sys

config_path, host_alias, roost_id, identity_file, ssh_user = sys.argv[1:]

with open(config_path, "r", encoding="utf-8") as f:
    content = f.read()

desired_lines = [f"Host {host_alias}", f"  HostName {host_alias}"]
if ssh_user:
    desired_lines.append(f"  User {ssh_user}")
desired_lines.extend([
    f"  IdentityFile {identity_file}",
    "  IdentitiesOnly yes",
    f"  ProxyCommand pigeons fly --stdio {roost_id}",
])
new_block = "\n".join(desired_lines) + "\n"

pattern = re.compile(
    rf"(?ms)^Host\s+{re.escape(host_alias)}(?:\s+[^\n]*)?\n(?:[ \t]+[^\n]*\n|[ \t]*\n)*"
)

if pattern.search(content):
    updated = pattern.sub(new_block, content, count=1)
else:
    sep = "" if not content or content.endswith("\n\n") else ("\n" if content.endswith("\n") else "\n\n")
    updated = content + sep + new_block

with open(config_path, "w", encoding="utf-8") as f:
    f.write(updated)
PY

# ---------------------------------------------------------------------------
# LOAD KEY INTO AGENT: Ensure ssh-agent is running and the private key is
# loaded, so the user doesn't have to enter a passphrase on every connection.
# Skips the add if the key fingerprint is already present (idempotent).
# ---------------------------------------------------------------------------
# Start ssh-agent if needed and add the key only if not already loaded
if [[ -z "${SSH_AUTH_SOCK:-}" ]]; then
  eval "$(ssh-agent -s)"
fi

key_fp="$(ssh-keygen -lf "$dest_priv" | awk '{print $2}')"
if ! ssh-add -l 2>/dev/null | grep -Fq "$key_fp"; then
  ssh-add "$dest_priv"
else
  echo "Key ($key_fp) is already loaded in ssh-agent."
fi

echo "Ready! Connect with: ssh ${ssh_user:+${ssh_user}@}${host_alias}"

EOF

# Make it executable
chmod +x "${dirN}/mvkeys.sh"

cd "$owd" && tar cf - "${utc}_Ed25519_Keypair_${name}" | nice -19 xz -vf9eC sha256 -T 2 > "$dirN.txz"
rm -rf ${dirN}
exit
________________________________________________________________________________
| Command | Action |
|--------|--------|
| `ssh-add -l` | List currently loaded keys |
| `ssh-add -d [key]` | Delete specified key from the agent |
| `ssh-add -D` | Delete **all** keys from the agent |

# echo -en "#!/bin/bash\nxz -dc \$1 | bash >" > "$owd/RSA_Keypair/bashxz"
# chmod +x "$owd/RSA_Keypair/bashxz"
# nice -19 xz -vf9ekC sha256 -T 2 "$owd/RSA_KeyGen.sh"
# mv "$owd/RSA_KeyGen.sh.xz" "$owd/RSA_Keypair/RSA_KeyGen.sh.xz"


The user on the client needs their `Private_RSA_Key` file located at

    /home/username/.ssh/Private_RSA_Key

The server needs to have the `Public_RSA.pub` file appended to the `authorized_keys` file for the corresponding user that key should be able to ssh in to.

    cat Public_RSA_Key.pub >> /home/username/.ssh/authorized_keys

The SSH Server needs to Ensure that the `/etc/ssh/sshd_config` contains the following lines, and that they are uncommented. The PermitRootLogin line may appear as `PermitRootLogin without-password` and NEED to be changed.

    PubkeyAuthentication yes
    RSAAuthentication yes
    PermitRootLogin yes

Then finally run `service ssh restart` on the server

________________________________________________________________________________

Old version

#!/usr/bin/env bash
set -euo pipefail # Exit immediately if a command or variable fails

# dirN="$owd/${utc}RSA_Keypair_$1"
# openssl genrsa -out ${dirN}/${utc}_private_key_$1.pem 4096
# openssl rsa -in ${dirN}/${utc}_private_key_$1.pem -pubout -out ${dirN}/${utc}_public_key_$1.pem

# 2. Restrict file permissions immediately (Owner read/write only)
chmod 600 "${dirN}/${utc}_private_key_${name}.pem"


________________________________________________________________________________

Optional: Restrict Even Further

If you want to lock the server down so only a specific user (or specific IP address) can use that key, add this to the bottom of /etc/ssh/sshd_config:
text
AllowUsers your_username
Use code with caution.
If you let me know:
• Your server's OS (e.g., Ubuntu, RHEL, macOS, Windows)
• Whether this is for interactive user logins or automated scripts/CI-CD
I can share extra hardening steps (like restricting the key to specific commands or IP addresses).

