# Orphan Browser Cleaner

A small Linux script that finds hidden Chrome browsers left running by AI coding agents and test tools, and stops them.

## Why

Agents and test tools open a headless browser, one with no window, to look at web pages. When the agent quits, that browser can keep running with nobody attached. If the page draws 3D, it keeps drawing on your processor.

Two of these once ran for eight hours on one of my machines. They used five processor cores and held it at 90°C before anyone noticed.

## Use it

```bash
git clone https://github.com/jebjarrell1974-debug/orphan-browser-cleaner.git
cd orphan-browser-cleaner
./clean-orphan-browsers.sh          # shows what it would stop
./clean-orphan-browsers.sh --stop   # stops them
```

It needs `bash`, `ps` and `ss`, which nearly every Linux has.

To run it every hour, type `crontab -e` and add this line with your own path:

```
17 * * * * /home/you/orphan-browser-cleaner/clean-orphan-browsers.sh --stop >> /home/you/browser-cleaner.log 2>&1
```

## What it will never stop

A browser has to pass every one of these before it's touched:

1. **No owner:** its parent program is gone, and it isn't a system service.
2. **No window:** it's headless, so nobody is looking at it.
3. **Started by a program:** it has a remote debugging port.
4. **Not in use:** nothing is connected to that port.
5. **Not new:** it's more than 30 minutes old. Set `MIN_AGE` in seconds to change that.

When it can't tell, it leaves the browser alone.

## Limits

- **Linux only,** and only Chrome, Chromium and browsers built on their names.
- **Browsers driven through a pipe** instead of a port aren't found.
- **Inside a container,** the main app can look like "no owner". Run it on the host, or look at the plain run first.

## Tests

```bash
bash test/run.sh
```

It starts harmless stand-ins for browsers and never touches your real ones.

Built by Jeb with Claude. MIT license, see [LICENSE](LICENSE).
