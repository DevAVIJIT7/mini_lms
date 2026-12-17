# Rails + PostgreSQL Read Replica Setup

**Project:** Mini LMS  
**Rails:** 8.1.4.1  
**PostgreSQL:** 18.4 (Homebrew)  
**Environment:** macOS / Local development

---

## 1. Understand the architecture

We want Rails to send write queries to the primary PostgreSQL server and read queries to a physical standby.

### Final architecture

```text
                   Rails Application
                          |
                ActiveRecord Connection
                          |
                ---------------------
                |                   |
           Writing Role        Reading Role
                |                   |
                v                   v
        PostgreSQL Primary   PostgreSQL Standby
            Port 5432            Port 5433
                |                   ^
                |                   |
                +---- WAL Streaming-+
```

| Component | Port | Purpose |
|---|---:|---|
| Primary PostgreSQL | 5432 | Read and write |
| Standby PostgreSQL | 5433 | Read-only |
| Rails writing role | 5432 | INSERT, UPDATE, DELETE |
| Rails reading role | 5433 | SELECT |

**Important:** PostgreSQL physical replication replicates the entire PostgreSQL cluster, not just one database.

Both servers contain the same database, for example `mini_lms_development`.

---

# Part A: Configure Rails multiple databases

## 2. Configure Rails database.yml

Initially, we used two independent databases to understand Rails read/write switching.

The initial configuration looked like this:

```yaml
development:
  primary:
    <<: *default
    database: mini_lms_development
    username: postgres
    password: root

  primary_replica:
    <<: *default
    database: mini_lms_development_replica
    username: mini_lms_readonly
    password: readonly
    replica: true
```

This is useful for learning Rails multiple-database configuration, but these databases are not automatically synchronized.

After setting up PostgreSQL streaming replication, we change the configuration.

### Final database.yml

```yaml
development:
  primary:
    <<: *default
    database: mini_lms_development
    host: localhost
    port: 5432
    username: avijitmajhi

  primary_replica:
    <<: *default
    database: mini_lms_development
    host: localhost
    port: 5433
    username: mini_lms_readonly
    password: readonly
    replica: true
```

Notice the differences:

- Both configurations use `mini_lms_development`.
- Primary connects to port `5432`.
- Standby connects to port `5433`.
- Primary uses the writing credentials.
- Standby uses the existing `mini_lms_readonly` account.
- `replica: true` identifies the standby to Rails.

Use environment variables or Rails credentials for passwords in production.

## 3. Configure ApplicationRecord

Rails uses connection roles to determine whether a query should go to the writing or reading database.

```ruby
class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  connects_to database: {
    writing: :primary,
    reading: :primary_replica
  }
end
```

If your database configurations exist only in development, you can conditionally configure the connection in development. In production, configure the appropriate primary and replica database entries as well.

### What are these roles?

| Role | Database configuration | Responsibility |
|---|---|---|
| writing | primary | Writes and normal default queries |
| reading | primary_replica | Read queries |

## 4. Test Rails connection switching

Open Rails console:

```bash
bin/rails console
```

Check the writing connection:

```ruby
ApplicationRecord.connected_to(role: :writing) do
  puts ApplicationRecord.current_role
  puts ApplicationRecord.connection_db_config.database
end
```

Expected:

```text
writing
mini_lms_development
```

Check the reading connection:

```ruby
ApplicationRecord.connected_to(role: :reading) do
  puts ApplicationRecord.current_role
  puts ApplicationRecord.connection_db_config.database
end
```

Expected:

```text
reading
mini_lms_development
```

At this stage, the database name is the same. The actual PostgreSQL server is different because the ports are different.

### Test read/write routing

```ruby
Course.create!(
  title: "PostgreSQL Streaming Replication",
  price_cents: 10000,
  description: "PostgreSQL Streaming Replication"
)
```

The insert uses the default writing role.

Check the writing connection:

```ruby
ApplicationRecord.connected_to(role: :writing) do
  Course.count
end
```

Check the reading connection:

```ruby
ApplicationRecord.connected_to(role: :reading) do
  Course.count
end
```

Initially, these counts can differ when using independent databases. Once actual streaming replication is configured, the standby should eventually reflect the primary's data.

---

# Part B: Configure PostgreSQL streaming replication

## 5. Verify the existing PostgreSQL installation

Check PostgreSQL version:

```bash
psql --version
```

Our environment:

```text
psql (PostgreSQL) 18.4 (Homebrew)
```

Check Homebrew services:

```bash
brew services list
```

Connect to the primary PostgreSQL server:

```bash
psql -h localhost -p 5432 -U avijitmajhi -d postgres
```

Run:

```sql
SHOW server_version;
SHOW data_directory;
SHOW config_file;
SHOW hba_file;
SHOW port;
```

These commands help identify the PostgreSQL version, data directory, configuration file, authentication file, and listening port.

Check replication-related settings:

```sql
SELECT
  current_setting('wal_level') AS wal_level,
  current_setting('max_wal_senders') AS max_wal_senders,
  current_setting('max_replication_slots') AS max_replication_slots;
```

We need:

- `wal_level = replica`
- `max_wal_senders` greater than zero
- Enough WAL senders for the number of standby connections.

## 6. Configure the primary PostgreSQL server

We need to enable WAL information required for physical replication.

Connect to the primary:

```bash
psql -h localhost -p 5432 -U avijitmajhi -d postgres
```

Run:

```sql
ALTER SYSTEM SET wal_level = 'replica';

ALTER SYSTEM SET max_wal_senders = 10;

ALTER SYSTEM SET max_replication_slots = 10;
```

These are persistent PostgreSQL configuration changes.

Restart the primary PostgreSQL server for the `wal_level` change to take effect.

For a Homebrew installation, first identify the service name:

```bash
brew services list
```

Then restart the appropriate PostgreSQL service, for example:

```bash
brew services restart postgresql@18
```

The service name can vary depending on how PostgreSQL was installed.

Verify:

```sql
SHOW wal_level;
SHOW max_wal_senders;
SHOW max_replication_slots;
```

Expected:

```text
wal_level = replica
max_wal_senders = 10
max_replication_slots = 10
```

## 7. Create a PostgreSQL replication user

We need a dedicated PostgreSQL account for the standby server to connect to the primary and receive WAL data.

Connect to the primary and run:

```sql
CREATE ROLE replicator
WITH REPLICATION
LOGIN
PASSWORD 'your-secure-password';
```

Verify:

```sql
SELECT
  rolname,
  rolreplication,
  rolcanlogin
FROM pg_roles
WHERE rolname = 'replicator';
```

Expected:

```text
rolname     | rolreplication | rolcanlogin
------------+----------------+------------
replicator  | t              | t
```

**Important:** This is not the same user as `mini_lms_readonly`.

We have two separate purposes:

| User | Purpose |
|---|---|
| replicator | PostgreSQL standby connects to primary for WAL streaming |
| mini_lms_readonly | Rails connects to the standby to execute SELECT queries |

## 8. Configure PostgreSQL host authentication

Find the primary's authentication configuration file:

```sql
SHOW hba_file;
```

Open the returned `pg_hba.conf` file.

Add the following entries:

```conf
# Physical replication connections from localhost
host    replication    replicator    127.0.0.1/32    scram-sha-256
host    replication    replicator    ::1/128         scram-sha-256
```

These entries allow the replication account to connect from localhost using password authentication.

Reload PostgreSQL configuration:

```sql
SELECT pg_reload_conf();
```

Alternatively:

```bash
pg_ctl -D /path/to/primary/data reload
```

Use the actual primary data directory returned by `SHOW data_directory`.

## 9. Create the standby data directory

We need a separate PostgreSQL data directory for the standby.

Do not use the Rails project directory or the primary PostgreSQL data directory.

Our standby directory:

```bash
mkdir -p ~/postgres/mini_lms_standby
```

This directory must be empty before the initial base backup.

The primary and standby must use compatible PostgreSQL major versions. In our case, both use PostgreSQL 18.

## 10. Copy the primary database cluster

We use PostgreSQL's `pg_basebackup` utility.

Run this from the macOS terminal, not from inside the PostgreSQL console:

```bash
pg_basebackup \
  -h localhost \
  -p 5432 \
  -U replicator \
  -D ~/postgres/mini_lms_standby \
  -Fp \
  -Xs \
  -P \
  -R
```

You may be prompted for the replication user's password.

### Explanation of the arguments

| Argument | Meaning |
|---|---|
| `-h localhost` | Primary server hostname |
| `-p 5432` | Primary server port |
| `-U replicator` | Replication username |
| `-D` | Standby data directory |
| `-Fp` | Plain directory format |
| `-Xs` | Stream WAL during backup |
| `-P` | Show backup progress |
| `-R` | Create standby configuration automatically |

The `-R` option is especially useful.

It creates:

- `standby.signal`
- Connection configuration in `postgresql.auto.conf`

These tell PostgreSQL to start in standby mode and connect to the primary.

**Do not rerun `pg_basebackup` over an existing populated data directory.** If you need to rebuild the standby, stop it and deliberately prepare a fresh empty directory first.

## 11. Verify standby configuration

Check the files:

```bash
ls -la ~/postgres/mini_lms_standby
```

Check the standby signal:

```bash
ls -l ~/postgres/mini_lms_standby/standby.signal
```

Check the automatically generated configuration:

```bash
cat ~/postgres/mini_lms_standby/postgresql.auto.conf
```

The file should contain a `primary_conninfo` setting with the replication username, primary address, port, and connection details.

Do not share its contents without redacting the password.

## 12. Start the standby PostgreSQL server

Start the standby on port `5433`:

```bash
pg_ctl \
  -D ~/postgres/mini_lms_standby \
  -o "-p 5433" \
  -l ~/postgres/mini_lms_standby.log \
  start
```

Expected:

```text
waiting for server to start.... done
server started
```

The primary continues running on port `5432`.

The standby now runs independently on port `5433`.

### If the standby fails to start

Check its log:

```bash
tail -n 60 ~/postgres/mini_lms_standby.log
```

Check whether port 5433 is occupied:

```bash
lsof -nP -iTCP:5433 -sTCP:LISTEN
```

Check the PostgreSQL major version:

```bash
psql --version
cat ~/postgres/mini_lms_standby/PG_VERSION
```

Do not delete the standby directory before inspecting the error.

---

# Part C: Verify PostgreSQL replication

## 13. Verify the standby is in recovery mode

Connect to the standby:

```bash
psql -h localhost -p 5433 -U avijitmajhi -d postgres
```

Run:

```sql
SELECT pg_is_in_recovery();
```

Expected:

```text
t
```

`true` means the PostgreSQL server is operating as a standby and replaying WAL data.

## 14. Verify streaming from the primary

Connect to the primary:

```bash
psql -h localhost -p 5432 -U avijitmajhi -d postgres
```

Run:

```sql
SELECT
  application_name,
  state,
  sync_state,
  client_addr
FROM pg_stat_replication;
```

Our successful result was:

```text
application_name | state     | sync_state | client_addr
-----------------+-----------+------------+-------------
walreceiver      | streaming | async      | ::1
```

Interpretation:

| Field | Meaning |
|---|---|
| application_name | Standby's connection name |
| state | `streaming` means WAL is being streamed |
| sync_state | `async` means asynchronous replication |
| client_addr | Standby's connection address |

At this point, the primary and standby are connected.

---

# Part D: Configure the Rails read-only user

## 15. Reuse the existing mini_lms_readonly user

We already created this PostgreSQL user while experimenting with Rails multiple databases.

We can reuse it.

Connect to the primary:

```bash
psql -h localhost -p 5432 -U avijitmajhi -d mini_lms_development
```

Check the user:

```sql
SELECT
  rolname,
  rolcanlogin,
  rolsuper
FROM pg_roles
WHERE rolname = 'mini_lms_readonly';
```

Check database connection permission:

```sql
SELECT has_database_privilege(
  'mini_lms_readonly',
  'mini_lms_development',
  'CONNECT'
);
```

Grant the necessary permissions if required:

```sql
GRANT CONNECT ON DATABASE mini_lms_development
TO mini_lms_readonly;

GRANT USAGE ON SCHEMA public
TO mini_lms_readonly;

GRANT SELECT ON ALL TABLES IN SCHEMA public
TO mini_lms_readonly;
```

Set default SELECT permissions for future tables created by `avijitmajhi`:

```sql
ALTER DEFAULT PRIVILEGES
FOR ROLE avijitmajhi
IN SCHEMA public
GRANT SELECT ON TABLES TO mini_lms_readonly;
```

If migrations are run by a different database role, configure default privileges for that role too.

These grants are made on the primary. PostgreSQL physical replication copies the changes to the standby.

## 16. Test the read-only user against the standby

Run:

```bash
psql \
  -h localhost \
  -p 5433 \
  -U mini_lms_readonly \
  -d mini_lms_development
```

Check:

```sql
SELECT COUNT(*) FROM courses;
```

It should return the current replicated course count.

Test that writes are rejected:

```sql
INSERT INTO courses (title)
VALUES ('Should Fail');
```

Expected: a read-only transaction error.

A physical standby is read-only regardless of the account's privileges on the primary.

---

# Part E: Connect Rails to the real standby

## 17. Update database.yml

Replace the old independent replica database configuration.

Old:

```yaml
database: mini_lms_development_replica
```

New:

```yaml
database: mini_lms_development
```

Final configuration:

```yaml
development:
  primary:
    <<: *default
    database: mini_lms_development
    host: localhost
    port: 5432
    username: avijitmajhi

  primary_replica:
    <<: *default
    database: mini_lms_development
    host: localhost
    port: 5433
    username: mini_lms_readonly
    password: readonly
    replica: true
```

Keep the rest of your database configurations, such as test, cache, queue, and cable, as appropriate for your project.

Restart your Rails server and console after changing the configuration.

## 18. Verify Rails writing connection

In Rails console:

```ruby
ApplicationRecord.connected_to(role: :writing) do
  puts ApplicationRecord.current_role

  puts ApplicationRecord.connection_db_config.database

  puts ApplicationRecord.connection_db_config.configuration_hash[:port]

  puts Course.count
end
```

Expected:

```text
writing
mini_lms_development
5432
```

## 19. Verify Rails reading connection

```ruby
ApplicationRecord.connected_to(role: :reading) do
  puts ApplicationRecord.current_role

  puts ApplicationRecord.connection_db_config.database

  puts ApplicationRecord.connection_db_config.configuration_hash[:port]

  puts Course.count
end
```

Expected:

```text
reading
mini_lms_development
5433
```

Use `ApplicationRecord` as the connection owner because `connects_to` is configured there.

## 20. Test real replication through Rails

Create a course using the writing role:

```ruby
Course.create!(
  title: "PostgreSQL Streaming Replication Test",
  price_cents: 10000,
  description: "Testing actual PostgreSQL replication"
)
```

Check the primary:

```ruby
ApplicationRecord.connected_to(role: :writing) do
  Course.find_by(
    title: "PostgreSQL Streaming Replication Test"
  )
end
```

Check the standby:

```ruby
ApplicationRecord.connected_to(role: :reading) do
  Course.find_by(
    title: "PostgreSQL Streaming Replication Test"
  )
end
```

The standby should eventually return the course.

Because we are using asynchronous replication, there can be a small delay between the primary commit and the standby seeing that data.

For safer explicit read blocks, use:

```ruby
ApplicationRecord.connected_to(
  role: :reading,
  prevent_writes: true
) do
  Course.count
end
```

This adds Active Record's protection against accidental write queries in that block.

---

# Part F: Optional automatic Rails read/write switching

## 21. Generate Rails multiple-database configuration

Rails provides a generator:

```bash
bin/rails g active_record:multi_db
```

It generates:

```text
config/initializers/multi_db.rb
```

Example configuration:

```ruby
Rails.application.configure do
  config.active_record.database_selector = {
    delay: 2.seconds
  }

  config.active_record.database_resolver =
    ActiveRecord::Middleware::DatabaseSelector::Resolver

  config.active_record.database_resolver_context =
    ActiveRecord::Middleware::DatabaseSelector::Resolver::Session
end
```

This configures Rails' automatic database selector middleware.

General behavior:

- GET and HEAD requests normally use the reading role.
- POST, PUT, PATCH, and DELETE requests use the writing role.
- The delay helps provide read-after-write consistency for the same session.

This middleware does not create PostgreSQL replication. It only chooses which configured database connection Rails should use.

For critical operations such as payment processing, order creation, and enrollment, explicitly use the writing role when reading immediately after a write is necessary.

---

# Part G: Operational commands

## 22. Useful PostgreSQL commands

### Check primary server

```bash
psql -h localhost -p 5432 -U avijitmajhi -d postgres
```

### Check standby server

```bash
psql -h localhost -p 5433 -U avijitmajhi -d postgres
```

### Check standby recovery state

```sql
SELECT pg_is_in_recovery();
```

Expected: `true` on standby, `false` on primary.

### Check active replication connections

Run on primary:

```sql
SELECT
  application_name,
  state,
  sync_state,
  client_addr
FROM pg_stat_replication;
```

### Check replication lag information

Run on primary:

```sql
SELECT
  application_name,
  state,
  write_lag,
  flush_lag,
  replay_lag
FROM pg_stat_replication;
```

These lag values can be NULL when PostgreSQL has no recent lag measurement to report. They should not be treated as a complete measure of replication health by themselves.

### Stop standby

```bash
pg_ctl \
  -D ~/postgres/mini_lms_standby \
  stop
```

### Start standby

```bash
pg_ctl \
  -D ~/postgres/mini_lms_standby \
  -o "-p 5433" \
  -l ~/postgres/mini_lms_standby.log \
  start
```

### Restart standby

```bash
pg_ctl \
  -D ~/postgres/mini_lms_standby \
  restart \
  -o "-p 5433"
```

### View standby logs

```bash
tail -f ~/postgres/mini_lms_standby.log
```

---

# Part H: Important production considerations

## 23. Things to remember

1. **Physical replication is cluster-wide.** It replicates all databases and roles in the PostgreSQL cluster, not only `mini_lms_development`.

2. **Migrations run on the primary.** Do not run migrations against the physical standby. Schema changes are replicated through WAL.

3. **Replication is asynchronous in our current setup.** A successful primary commit does not guarantee that the standby has replayed it immediately.

4. **Read-after-write consistency matters.** Use the primary for critical reads immediately following writes, particularly payment and enrollment workflows.

5. **A standby is not a backup.** Accidental deletes and corruptions can also replicate. Maintain independent backups.

6. **Failover is not automatic.** If the primary fails, you need an explicit promotion and application connection/failover strategy.

7. **The standby should not accept application writes.** Use a read-only Rails account and `replica: true`.

8. **Monitor replication health.** Check `pg_stat_replication`, replication lag, server availability, and WAL retention.

9. **Do not expose replication credentials.** Keep passwords in environment variables or a secure secrets manager.

10. **Production requires network security.** Restrict replication access, use secure authentication, and configure TLS where appropriate.

---

# Final architecture checklist

- [ ] Rails has `writing` and `reading` roles.
- [ ] Primary PostgreSQL listens on port 5432.
- [ ] Standby PostgreSQL listens on port 5433.
- [ ] Primary has `wal_level = replica`.
- [ ] Replication role exists.
- [ ] Primary `pg_hba.conf` permits replication connections.
- [ ] Standby was initialized using `pg_basebackup`.
- [ ] Standby has `standby.signal`.
- [ ] Standby returns `pg_is_in_recovery() = true`.
- [ ] Primary reports `state = streaming`.
- [ ] Existing `mini_lms_readonly` user can connect to standby.
- [ ] Rails writing role connects to port 5432.
- [ ] Rails reading role connects to port 5433.
- [ ] A course inserted on primary becomes visible on standby.
- [ ] Standby rejects write queries.

**Result:** Rails uses Active Record's multiple-database support, while PostgreSQL handles actual physical streaming replication independently.