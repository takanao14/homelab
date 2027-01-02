# onepassword_cli Role

Installs the 1Password CLI (`op`) on `toolbox1` from the pinned upstream package,
so the operator account can decrypt SOPS files remotely
([ADR-0100](../../../docs/adr/0100-remote-operator-sops-via-1password-cli-sessions.md)).
The role stores no credentials. The binary is available to every account, but
only the operator signs in.

## Operator setup

Do this once over SSH as the operator. Enter the Secret Key and account password
only at the prompts:

```bash
op account add
```

Set the command that prints the operator AGE key in `~/.zshenv`:

```bash
export SOPS_AGE_KEY_CMD='op document get <AGE key document>'
```

Remove any plaintext copy of the operator key from `~/.config/sops/age/keys.txt`;
SOPS also reads that file, which bypasses the sign-in.

## Usage

Sign in only for operator tasks, and sign out afterwards:

```bash
eval "$(op signin)"
op signout
```

While signed in, any process of the operator account may reach everything the
1Password account can read. Do not run AI agents or Rex under that account.

If `toolbox1` may be compromised, deauthorize it in the 1Password account, then
regenerate the Secret Key and change the account password.

## Applying

Run [playbooks/services/toolbox_operator.yaml](../../playbooks/services/toolbox_operator.yaml).
