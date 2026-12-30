# state_backup Role

Copies the state of Forgejo, NetBox or MeshCentral to TrueNAS every day
([ADR-0098](../../../docs/adr/0098-daily-service-state-backups-on-truenas.md)).
`state-backup.timer` runs one dump script per service, uploads a single
`<service>.tar.gz` over SFTP, reads it back, and only then replaces the previous
one. Snapshots on TrueNAS provide the history. A failed run retries three times,
10 minutes apart; `ServiceStateBackupStale` fires after two days without success.

| Service | Archive contents | Not included |
|---------|------------------|--------------|
| `forgejo` | `db/forgejo.db`, `files.tar` (repositories, attachments, LFS, keys) | Packages, Actions logs and artifacts, indexes |
| `netbox` | `netbox.dump` (`pg_dump -Fc`), `files.tar` (media, reports, scripts) | Valkey queues |
| `meshcentral` | `meshcentral.zip` (its own daily autobackup), `files.tar` | Earlier autobackups |

Forgejo keeps running, so its database and repositories are copied moments apart. A
repository deleted or renamed in between is inconsistent in that archive only; use
the previous snapshot for it.

Configuration and secrets deployed by Ansible are not in the archives. A restore
needs the same SOPS values, notably `forgejo_secret_key`, `netbox_secret_key` and
`netbox_api_token_pepper`.

## TrueNAS setup

1. Create the dataset `tank1/service-backup` with a 20 GiB quota, owned by
   `root:root` with mode `0755` (the SFTP chroot requires this).
2. Create the group `service-backup` and the users `backup-forgejo`,
   `backup-netbox` and `backup-meshcentral`: primary group `service-backup`, home
   `/mnt/tank1/service-backup/<user>` with mode `0700`, shell `nologin`,
   password disabled.
3. Add these auxiliary parameters to the SSH service, keep password login off,
   and start it automatically:

   ```text
   Match Group service-backup
       ChrootDirectory /mnt/tank1/service-backup
       ForceCommand internal-sftp
       AllowTcpForwarding no
       X11Forwarding no
   ```

4. Add a daily periodic snapshot task for the dataset at 05:00, kept for one year.
5. Put the SSH host public key in `state_backup_server_host_key`, after comparing
   its fingerprint with the one shown in the TrueNAS shell.
6. Run the service playbook with `--tags state_backup` and add the public key it
   prints to the matching user. Repeat this when a host is rebuilt.

Start the first run with `sudo systemctl start state-backup.service`.

## Restore

First disable the backup, so that neither a scheduled run, a pending retry nor a
reboot replaces the latest archive with an empty or half-restored instance:

```bash
systemctl disable --now state-backup.timer
systemctl stop state-backup.service
```

Fetch the archive as root into an empty directory with mode `0700`, and extract it
there. The host's own transfer key can read the snapshots too:

```bash
service=netbox
server=$(cut -d' ' -f1 /etc/state-backup/known_hosts)
fetch=(sftp -F /dev/null -i /etc/state-backup/id_ed25519 -o IdentitiesOnly=yes
  -o UserKnownHostsFile=/etc/state-backup/known_hosts -o GlobalKnownHostsFile=/dev/null
  -o StrictHostKeyChecking=yes)
"${fetch[@]}" "backup-$service@$server:/backup-$service/$service.tar.gz" .
# Or an older one; list the names with: echo 'ls -1 /.zfs/snapshot' | "${fetch[@]}" "backup-$service@$server"
"${fetch[@]}" "backup-$service@$server:/.zfs/snapshot/<name>/backup-$service/$service.tar.gz" .
```

A rebuilt host has a new key. The playbook in step 6 above also starts the timer, so
disable the backup again before adding the new key to TrueNAS; until then nothing can
be uploaded. Alternatively, copy the archive from the dataset on TrueNAS.

Restore into the same or a newer service version. The steps below move the current data to a
sibling `pre-restore` directory, so that newer files do not mix with the restored
ones; delete it after checking the result.

Finally run `systemctl enable --now state-backup.timer`.

### Forgejo

```bash
systemctl stop forgejo
install -d -m 0700 /var/lib/forgejo/pre-restore
mv /var/lib/forgejo/{data,repos} /var/lib/forgejo/pre-restore/
tar -xpf files.tar -C /var/lib/forgejo
install -o git -g git -m 0644 db/forgejo.db /var/lib/forgejo/data/forgejo.db
runuser -u git -- sqlite3 /var/lib/forgejo/data/forgejo.db \
  'DELETE FROM package_file; DELETE FROM package_blob; DELETE FROM package_blob_upload;
   DELETE FROM package_property; DELETE FROM package_version; DELETE FROM package;'
systemctl start forgejo
```

Publish the container images again afterwards. The `DELETE` statements are required
because the package files are not in the archive: without them Forgejo treats their
contents as already stored, accepts a new upload, and cannot serve it.

### NetBox

```bash
podman exec netbox-postgres createdb -U netbox restored
podman exec -i netbox-postgres pg_restore -U netbox -d restored --exit-on-error <netbox.dump
```

Continue only if that succeeded; the running database is untouched until here.

```bash
systemctl stop netbox netbox-worker
podman exec netbox-redis valkey-cli FLUSHALL
podman exec netbox-redis-cache valkey-cli FLUSHALL
podman exec netbox-postgres psql -U netbox -d postgres -v ON_ERROR_STOP=1 \
  -c 'ALTER DATABASE netbox RENAME TO pre_restore' \
  -c 'ALTER DATABASE restored RENAME TO netbox'
install -d -m 0700 /opt/netbox/pre-restore
mv /opt/netbox/{media,reports,scripts} /opt/netbox/pre-restore/
tar -xpf files.tar -C /opt/netbox
systemctl start netbox netbox-worker
```

Flushing Valkey drops queued jobs and cached objects newer than the restored
database. Drop the `pre_restore` database together with the `pre-restore` directory.

### MeshCentral

```bash
systemctl stop meshcentral
install -d -m 0700 /opt/meshcentral/pre-restore
mv /opt/meshcentral/meshcentral-{data,files,web,backups} /opt/meshcentral/pre-restore/
install -d -m 0750 /opt/meshcentral/meshcentral-backups
umask 077
python3 -m zipfile -e meshcentral.zip /opt/meshcentral
tar -xpf files.tar -C /opt/meshcentral
systemctl start meshcentral
```

Agents keep trusting the server only if the certificates in `meshcentral-data`
are restored. Run the MeshCentral playbook with `--tags meshcentral` afterwards to
correct permissions; a full run would also start the backup timer.

The old autobackups are moved away because they would otherwise be uploaded. Enable
the timer only after MeshCentral has written a new one.
