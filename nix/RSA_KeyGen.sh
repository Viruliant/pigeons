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
utc=`date -u "+%Y.%m.%dT%H.%M.%SZ"` #UTC Time (filename safe)
owd="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )" #Path to THIS script.

cd $owd
dest_dir="$HOME/.ssh"

#!/usr/bin/env bash
key_base="$(basename $(ls *_private_key_*.pem))"
pub_key="$(basename $(ls *_public_key_*.pem))"

# Extract identifier from filename
# identifier=$(echo "$key_base" | sed -E 's/.*private_key_(.*)\.pem/\1/')

echo $key_base
echo $pub_key
echo "moving keys from $owd into $dest_dir"

if [ ! -d "$dest_dir" ]; then
    mkdir -p "$dest_dir"
    echo "Created directory: $dest_dir"
else
    echo "Directory already exists: $dest_dir"
fi

# Move and rename keys
mv "$key_base" "$dest_dir/$key_base"
mv "$pub_key" "$dest_dir/$pub_key"

# Set permissions
chmod 600 "$dest_dir/$key_base"
chmod 644 "$dest_dir/$pub_key"

# Add to ssh-agent
eval "$(ssh-agent -s)"
ssh-add "$dest_dir/$key_base"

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

