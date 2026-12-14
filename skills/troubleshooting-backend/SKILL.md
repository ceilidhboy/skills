---
name: troubleshooting-backend
description: Troubleshooting Laravel, PHP, and backend-related errors.
author: Mike Scott
version: '1.1.0'
updated: '2026-12-14'
---

# Troubleshooting Backend Issues

## When to Activate This Skill

Activate this skill when encountering:
- Laravel framework errors or exceptions
- PHP errors or type errors
- Database connection or query errors
- Route registration issues
- Controller or action problems
- Artisan command failures
- Type generation failures (PHP → TypeScript)

## Common Backend Issues and Solutions

### Route Registration Issues

**Problem**: Wayfinder action file not generated, import fails
**Cause**: Route not registered in `routes/web.php`
**Solution**:
1. Check `routes/web.php` for the route registration
2. Verify the controller class name matches
3. Run `php artisan wayfinder:generate --no-interaction`
4. Verify the file exists in `resources/js/actions/`

See the `routing-and-controllers` skill for detailed workflow.

### Type Generation Failures

**Problem**: TypeScript types not updating after PHP changes
**Cause**: `php artisan typescript:transform` not run
**Solution**:
```bash
php artisan typescript:transform
```

Then regenerate Wayfinder:
```bash
php artisan wayfinder:generate --no-interaction
```

### Artisan Command Failures

**Problem**: Artisan commands fail or hang
**Cause**: Configuration cache or stale files
**Solution**:
```bash
php artisan config:clear
php artisan cache:clear
php artisan view:clear
```

Then retry the command.

### A 5xx with nothing in `storage/logs`

**Symptom**: the browser or CDN shows a 5xx (often a Cloudflare `502 Bad gateway`), and `storage/logs/laravel.log` is empty or has no entry for the request.

**Rule**: an empty Laravel log means the PHP worker died before Laravel could catch or log anything — SIGKILL, segfault, or the process supervisor killing it. Laravel's log is the wrong place to look; stop reading it and go one layer down.

Work in this order, and let each step eliminate a rival rather than suggest a theory:

1. **php-fpm's own log** (`/var/log/php<ver>-fpm.log`, Forge: Server → Logs). Two message shapes, and the difference is the diagnosis:
   - `child N exited on signal 9 (SIGKILL)` / `signal 11 (SIGSEGV)` — the child was signalled.
   - `child N exited with code 137` — reported as an *exit code*, not a signal; check `grep -c 'exited on signal'` before concluding anything from the word "code".
   - `execution timed out (30.0 sec), terminating` — grep for this explicitly. If it is absent, `request_terminate_timeout` is not the cause, whatever the value in the pool config looks like.
2. **nginx error log**. `recv() failed (104: Connection reset by peer) while reading response header from upstream` means nginx connected, sent the request, and the worker died mid-response. `connect() failed (111: Connection refused)` is a different fault (no worker listening); `upstream timed out` is a third.
3. **Kernel and cgroup**, for the memory question: `dmesg -T` / `journalctl -k` for `Killed process`, and `/sys/fs/cgroup/system.slice/<unit>/memory.events` for `oom_kill`. Zero OOM lines plus a healthy RSS reading means memory is not the mechanism, and you should say so rather than keep testing the theory.
4. **How long did it actually run?** The nginx access log's `request_time` (or the gap between fpm spawn and exit) settles whether this is a timeout at all. A 2-second failure cannot be a 30-second timeout.

**When the logs stop explaining it, probe from inside the process.** Add a temporary writer to `public/index.php` and call it at request start, after each statement in the suspect controller, and from `register_shutdown_function`:

```php
if (! function_exists('fpm_probe')) {
    function fpm_probe(string $stage): void
    {
        @file_put_contents(__DIR__.'/../storage/logs/probe.log', sprintf(
            "%s %-22s %s peak=%.1fMB last=%s\n",
            date('c'), $stage, $_SERVER['REQUEST_URI'] ?? '-',
            memory_get_peak_usage(true) / 1048576,
            ($e = error_get_last()) ? json_encode($e) : 'none'
        ), FILE_APPEND);
    }
}
fpm_probe('start');
register_shutdown_function(static fn () => fpm_probe('shutdown'));
```

Shutdown handlers run when the script calls `exit()` — including on a fatal — but **not** when the process is SIGKILLed or segfaults. So the log itself names the mechanism:

| probe.log contains | Conclusion |
|---|---|
| `start` + `shutdown`, `last=none` | PHP finished the request; the fault is above it (nginx/FastCGI/proxy) |
| `start` + stages, no `shutdown` | the process was killed mid-request; the last stage line is the statement |
| only `start` | the request never reached application code |
| nothing, or the file is missing | the script never ran, or `storage/logs` is not writable by the site user — which is itself worth knowing |

**Then measure the allocation instead of guessing it.** Load the suspect data from the CLI on the box, outside the web path, and print the cost:

```bash
php artisan tinker --execute='
$p = \App\Models\Property::findOrFail(949);
printf("row: peak %.1fMB\n", memory_get_peak_usage(true)/1048576);
$g = $p->galleries()->get();
printf("related: %d rows, %.1fMB payload, peak %.1fMB\n",
  $g->count(), strlen(serialize($g->toArray()))/1048576, memory_get_peak_usage(true)/1048576);'
```

An Eloquent row costs roughly 10KB hydrated when the table carries wide text columns, so a `get()` over tens of thousands of rows is hundreds of megabytes. That is the arithmetic that explains a SIGKILL when the kernel log is quiet because the box ran out of *available* memory without an OOM event.

**Pitfalls that cost time**:

- **Compare the current failure against the same page when the code is known good.** If the route still dies with the suspect branch reverted, the fault predates the change and the revert was the wrong response. Establish that first; it prevents a day of debugging someone else's commit.
- **Do not accept "it's a timeout" from a config file.** `request_terminate_timeout` in the pool is a setting, not an event; the event is a log line.
- **A prompt that fails in ~2 seconds is not a timeout.** Timeouts are as slow as their setting.
- **`function_exists()` on the bare interpreter is not the same question as inside the app.** Composer polyfills (`symfony/polyfill-mbstring` and friends) provide functions the platform lacks, so `/usr/bin/php8.2 -r 'var_dump(function_exists("mb_trim"));'` can say no while the application has it. Ask the app.
- **A dependency-resolution break shows up as a startup crash with a traceback, not as a 5xx.** Read the daemon or CLI log, not the web log.

### Database Errors

**Problem**: Database connection fails or queries error
**Cause**: Environment variables, migrations not run, or schema issues
**Solution**:
1. Check `.env` file for correct database credentials
2. Run `php artisan migrate` if migrations pending
3. Check database schema with `php artisan tinker` and query directly

### PHP Type Errors

**Problem**: Static analysis or runtime type errors
**Cause**: Missing type hints or incorrect types
**Solution**:
1. Run `composer fix` to check Larastan analysis
2. Add proper type hints to methods and properties
3. Check the error message for the exact location and fix

## Diagnostic Commands

```bash
# Check configuration
php artisan config:show

# Run static analysis
vendor/bin/phpstan analyse

# Check routes
php artisan route:list

# Test database connection
php artisan tinker
```

## When to Activate Other Skills

- **Frontend errors appearing**: Activate `troubleshooting-frontend`
- **Routing/controller questions**: Activate `routing-and-controllers`
- **Testing failures**: Activate `pest-testing`

