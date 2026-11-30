
Below is how to integrate the key-only enforcement directly into 
your `pigeons.nix` module (or alongside it in `configuration.nix`).

---

### How to Apply & Deploy

Steps 1-4 happen on Alice's machine (`target_machine`). Only one
message is ever sent to Bob: the finished tarball in step 5.

*(The timestamps in the file names below are examples - yours will
match the UTC time you ran the script, e.g. `2026.11.30T14.03.22Z`.)*

1. **Generate the key pair on Alice's machine (`target_machine`)**
with `RSA_KeyGen.sh`, passing a name for Bob's key:

```bash
./RSA_KeyGen.sh bob
```

This packs the Ed25519 key pair, the `mvkeys.sh` helper, and a copy
of the script into a tarball named
`2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz` (the folder is deleted
after packing).

Grab the single-line `ssh-ed25519 ...` text out of the generated 
`.pub` file inside the tarball - you will insert it into
`configuration.nix` in the next step:

```bash
xz -dc 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz | \
  tar xOf - \
  2026.11.30T14.03.22Z_Ed25519_Keypair_bob/2026.11.30T14.03.22Z_public_key_bob.pub
```

2. **Configure your `configuration.nix`** and **Rebuild the NixOS configuration:**

On NixOS, you do not manually edit `/etc/ssh/sshd_config` or
`chmod ~/.ssh` on the server - you declare those settings in
`services.openssh` and
`users.users.<name>.openssh.authorizedKeys.keys` so Nix builds
the exact SSH configuration and permissions automatically.
Paste the `ssh-ed25519 ...` line from step 1 into `authorizedKeys`
on Alice's target NixOS machine (`target_machine`):

```nix
{
  imports = [ ./flake_pigeons/pigeons.nix ];

  services.pigeons = {
    enable = true;
    sshUser = "alice";
    authorizedKeys = [
      "ssh-ed25519 AAAABBBBCCCC user@host"  # <- the .pub text from step 1
    ];
  };
  # uncomment the following for Pigeons-Only SSH
  # services.openssh.listenAddresses = [ # Optional for Pigeons-Only SSH
  #   { addr = "127.0.0.1"; port = 22; }
  #   { addr = "::1"; port = 22; }
  #   # Because Pigeons tunnels SSH locally (`127.0.0.1` -> 
  #   # `cfg.sshPort`), you don't even need `sshd` listening on your 
  #   # public network interfaces if Pigeons is your only remote access 
  #   # method. You can bind `sshd` strictly to localhost in 
  #   # `configuration.nix`:
  # ]; # Pigeons-Only SSH keeps port 22 completely closed to net scans 
}
```

The `./flake_pigeons/pigeons.nix` module referenced by `imports`
above can be fetched with:

```bash
cd /path/to/configuration.nix
mkdir -p flake_pigeons
curl -LO https://raw.githubusercontent.com/Viruliant/pigeons/main/nix/example_module.nix && mv example_module.nix ./flake_pigeons/pigeons.nix
```

*(Point `cd` at the directory that holds your `configuration.nix`;
the `mkdir -p` is only needed if the `flake_pigeons` folder doesn't
exist yet.)*

3. **Confirm Pigeons is running and grab your Roost ID** on Alice's `target_machine`:

run `sudo nixos-rebuild switch` or whatever build command you are using

```bash
pigeons service status
```

*(If that prints nothing, check
`systemctl status pigeons.service` and
`cat /etc/pigeons/endpoint_id`.)*

4. **Generate `pigeoncode.txt` and add it to the tarball** on Alice's
`target_machine` - `mvkeys.sh` reads this file to learn the Roost ID
and host name:

```bash
tar xf 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz
echo "--id $(cat /etc/pigeons/endpoint_id) --name target_machine" \
  > 2026.11.30T14.03.22Z_Ed25519_Keypair_bob/pigeoncode.txt
tar cf - 2026.11.30T14.03.22Z_Ed25519_Keypair_bob | nice -19 xz -vf9eC sha256 -T 2 \
  > 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz
chmod 600 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz
```

`chmod 600` locks the tarball to Alice alone - only she can read or
write it; no other user or program running under another account can
open it.

5. **Send the finished tarball to Bob's machine (`remote_machine`)** -
this is the only transfer you make:

```bash
scp 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz bob@remote_machine:
```

6. **Unpack the tarball and run the helper** on Bob's `remote_machine`:

```bash
xz -dc 2026.11.30T14.03.22Z_Ed25519_Keypair_bob.txz | tar xf -
cd 2026.11.30T14.03.22Z_Ed25519_Keypair_bob
./mvkeys.sh alice
```

`mvkeys.sh` moves the keys into `~/.ssh` (namespaced with the first
8 characters of the Roost ID), registers the route with `pigeons
add`, writes the `Host` block into `~/.ssh/config`, and loads the
private key into `ssh-agent`. It ends by printing the exact command
to connect, for example:

```bash
ssh alice@target_machine-abc12345
```

7. **Verify before closing your current session:**
Open a second terminal on Bob's machine and test logging in through
Pigeons:

```bash
ssh alice@target_machine-abc12345
```

`~/.ssh/config` is already written by `mvkeys.sh` - it pins the key
and routes SSH through Pigeons:

```ssh-config
Host target_machine-abc12345
  HostName target_machine-abc12345
  User alice
  IdentityFile ~/.ssh/2026.11.30T14.03.22Z_private_key_bob_abc12345.pem
  IdentitiesOnly yes
  ProxyCommand pigeons fly --stdio <ROOST_ID>
```

*(If you registered the route by hand with `pigeons add` instead of
running `mvkeys.sh`, just add `User alice`,
`IdentityFile /path/to/private_key.pem`, and `IdentitiesOnly yes`
under the `Host` block it wrote.)*

---------------------

Your SSH configuration is completely locked down and active as soon
as the rebuild finishes - nothing to edit by hand and no reboot
needed. Every directive from the hardening guide is applied
declaratively by the module:

* **`AllowUsers alice`**: Only `alice` can authenticate over SSH.
* **`PubkeyAuthentication yes`**: Public key login is enabled.
* **`PasswordAuthentication no`**, **`KbdInteractiveAuthentication no`**, **`ChallengeResponseAuthentication no`**: All password-based and interactive challenge logins are disabled.
* **`ListenAddress 127.0.0.1:22`** & **`::1:22`**: `sshd` is bound exclusively to localhost so only Pigeons can reach it.
* **`AuthorizedKeysFile ... /etc/ssh/authorized_keys.d/%u`**: NixOS wrote your authorized key into `/etc/ssh/authorized_keys.d/alice`.
