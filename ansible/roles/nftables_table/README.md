# nftables_table Role

Loads a rules file deployed by another role through the stock `nftables.service`
and restores the rules if they are missing or altered. Import it after deploying
the file, and make the protected service require `nftables.service`: stopping or
restarting `nftables.service` then also stops or restarts that service.
The role removes the stock `ExecStop`, so the rules stay loaded while the unit is
stopped; use `nft` to remove them.

Do not use it on hosts where other software manages nftables rules, such as
Docker or ufw: loading `/etc/nftables.conf` flushes every table.

| Variable | Description |
|----------|-------------|
| `nftables_table_name` | Name of the `inet` table that the file defines |
| `nftables_table_rules_file` | Absolute path of the rules file on the host |
