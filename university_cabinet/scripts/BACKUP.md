# Backup and restore (University Cabinet)

PostgreSQL runs on Windows (outside Docker). Backups go to `C:\UniversityCabinetBackups`.
Run scripts with: `powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\<name>.ps1 [options]`

## Backup
- `backup.ps1 -CheckOnly`     check settings and connection, create nothing
- `backup.ps1`                create `university_cabinet_<timestamp>.dump` + `.sha256`
- `backup.ps1 -KeepLast 30`   also delete backup files older than the newest 30
- Log: `C:\UniversityCabinetBackups\backup.log`. Exit code 0 = success, 1 = failure.

## Restore (always into a NEW database)
- `restore.ps1 -BackupFile <path>`                     -> database `university_cabinet_restore_test`
- `restore.ps1 -BackupFile <path> -TargetDatabase university_cabinet_recovered`
- `-CompareWithProduction` adds read-only row counts from production for comparison.
- Refuses the production name, system databases and any database that already exists.
- The script never drops or overwrites any database. Remove scratch databases yourself in pgAdmin.

## Disaster recovery of production (manual, never scripted)
1. Restore the chosen backup into a new database, for example `university_cabinet_recovered`, and inspect it.
2. Stop the app: `docker compose stop nginx web`.
3. In pgAdmin or psql, RENAME (do not drop) production: `ALTER DATABASE university_cabinet RENAME TO university_cabinet_old_YYYYMMDD;`
4. Rename the recovered copy: `ALTER DATABASE university_cabinet_recovered RENAME TO university_cabinet;`
5. Start the app: `docker compose start web nginx`. Keep the `_old_` database until you are sure.
Renaming requires that nobody is connected to the database being renamed.

## Security
- Backups contain password hashes, grades and personal data. Keep the folder private.
- A backup on the same disk as PostgreSQL does not survive a disk failure: copy the folder to another drive or cloud storage regularly.
- `.env` is read only to obtain `DATABASE_URL_WINDOWS`; no secret is printed or logged.


Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias "Wi-Fi" | Select-Object IPAddress