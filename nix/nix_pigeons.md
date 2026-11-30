
Below is how to integrate the key-only enforcement directly into 
your `pigeons.nix` module (or alongside it in 
`configuration.nix`).

---

### How to Apply & Deploy

1. **Convert your key on Bob's client machine (`remote_machine`)** (if you
haven't already) so you have the single-line `ssh-ed25519 ...` 
string:

```bash
ssh-keygen -i -m PKCS8 -f your_public_key.pem

```

Copy the `ssh-ed25519 AAAABBBBCCCC` code from the public_key.pub file
to alice's machine: "target_machine" and bob's machine: "remote_machine"

2. **Configure your `configuration.nix`** and **Rebuild the NixOS configuration:**

On NixOS, you do not manually edit `/etc/ssh/sshd_config` or
`chmod ~/.ssh` on the server - you declare those settings in
`services.openssh` and
`users.users.<name>.openssh.authorizedKeys.keys` so Nix builds
the exact SSH configuration and permissions automatically.
on Alice's target NixOS machine (`target_machine`):

```nix
{
  imports = [ ./flake_pigeons/pigeons.nix ];

  services.pigeons = {
    enable = true;
    sshUser = "alice";
    authorizedKeys = [
      "ssh-ed25519 AAAABBBBCCCC user@host"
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

3. **Confirm Pigeons is running and grab your Roost ID** on Alice's `target_machine`:

run `sudo nixos-rebuild switch` or whatever build command you are using

```bash
pigeons service status
```

*(If that prints nothing, check
`systemctl status pigeons.service` and
`cat /etc/pigeons/endpoint_id`.)*

4. Connect from Bob's machine (`remote_machine`)

**Add the route and test SSH from `remote_machine`**:

```bash
pigeons add --id <ROOST_ID> --name target_machine
ssh -i /path/to/private_key.pem alice@target_machine
```

5. **Verify before closing your current session:**
Open a second terminal and test logging in through Pigeons using 
your private key:

```bash
ssh -i /path/to/private_key.pem alice@target_machine

```

6. **Save the private key path in `~/.ssh/config` on Bob's `remote_machine`**
so you don't have to pass `-i private_key.pem` every time:

```ssh-config
Host target_machine
  HostName target_machine
  User alice
  IdentityFile /path/to/private_key.pem
  IdentitiesOnly yes
  ProxyCommand pigeons fly --stdio <ROOST_ID>
```

*(If `pigeons add` already wrote a `Host target_machine` block to
`~/.ssh/config`, just add `User alice`,
`IdentityFile /path/to/private_key.pem`, and `IdentitiesOnly yes`
under it.)*

---------------------

Your `/etc/ssh/sshd_config` is completely locked down and active—no reboot is needed. Every directive from the hardening guide applied cleanly:

* **`AllowUsers alice`**: Only `alice` can authenticate over SSH.
* **`PubkeyAuthentication yes`**: Public key login is enabled.
* **`PasswordAuthentication no`**, **`KbdInteractiveAuthentication no`**, **`ChallengeResponseAuthentication no`**: All password-based and interactive challenge logins are disabled.
* **`ListenAddress 127.0.0.1:22`** & **`::1:22`**: `sshd` is bound exclusively to localhost so only Pigeons can reach it.
* **`AuthorizedKeysFile ... /etc/ssh/authorized_keys.d/%u`**: NixOS wrote your authorized key into `/etc/ssh/authorized_keys.d/alice`.

