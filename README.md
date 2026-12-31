# Movie dashboard

A single-page movie list. Mark films as watched, rate them, star your favourites, keep track of what you are watching, and get suggestions for what to watch next.

## Use it online

Open https://danktanklord.github.io/movie-dashboard/home. It updates by itself, and Chrome and Edge can install it as an app. Your ratings are saved in your own browser.

## Download it

1. Choose **Code**, then **Download ZIP**, and unzip it.
2. Put the folder somewhere permanent **before** you rate anything.
3. Open `home.html` in your browser.

`movie-dashboard.html` is the same page under its old name. If you already use it, keep opening that one, because your ratings may be saved with that file.

Your ratings and lists are saved in your browser, not in the file. Moving or renaming the file, switching browser or clearing browser data can hide or remove them. To back them up or move them, choose **Setup**, then **Export ratings**, and **Import ratings** in the other place.

The "Open on Stremio" links need [Stremio](https://www.stremio.com/) installed. The rest works without it. Choose **Setup** at the top right of the page for the steps. The page gets its font from Google Fonts and looks up films in Stremio's Cinemeta database.

It has been tested on Windows in Firefox and Chrome.

## Get updates (Windows)

Double-click `Update Movie Dashboard.cmd` in this folder, then refresh the page. You don't need a Github account.

- It downloads the newest public version from Github and replaces the old files here. It sends nothing about you or your ratings.
- Your ratings, favourites and lists stay, because they are saved in your browser. Keep the page you open where it is, with the same name.
- Files it replaces are copied to the `.backups` folder first, and the three newest backups are kept. It never deletes your other files.
- If you changed the page yourself, an update replaces your changes. Your version will be in `.backups`.

The first time, Windows may warn you because the file came from the internet. You can open it in Notepad to see what it does. If you trust it, choose **More info**, then **Run anyway**.

The page checks Github for a new version when you open it, and shows a notice if there is one. It can take a few minutes to appear after an update is uploaded. On a Mac or phone, download the ZIP again instead.

## Make your own version

Choose **Fork** on GitHub to get your own copy, then edit `home.html`. All the code is in that one file.

## Project dashboard (optional, Windows only)

`project-dashboard` is the progress page used while building this with Claude Code. It shows the change log, decisions and test results from the original project. In that history, `movie-dashboard-1.html` is the original name of `home.html`. You don't need it to use the movie dashboard.

To open it, run this from the main folder, then go to http://localhost:8765:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File project-dashboard\server.ps1
```

`-ExecutionPolicy Bypass` lets this one script run without changing your Windows settings. Read the script first if you want to know what it does. The page is only available on your own PC. Press Ctrl+C to stop it.

The page changes only when Claude, or you, run `update.ps1`. Clicking an answer saves it in `answers.jsonl`.

### Live "Doing now" line

This needs a Claude Code hook, which is not switched on by default. To use it, copy the contents of `project-dashboard/hook-example.json` into `.claude/settings.local.json` in the main folder, then start Claude Code from that folder. If you already have that file, merge the `hooks` section in instead of replacing the file.

### Upload your changes to Github

The project page can send your changes to your own fork. You need a Github account, but not Claude or Git.

1. Install Github's free command-line tool once: `winget install --id GitHub.cli --exact --source winget`
2. Open the project page and choose **Link Github**. Sign in on Github's website with the code shown in the window that opens. The page never sees your password.
3. Choose **Upload to Github**, then **Make my fork** the first time. Check the list of files, then choose **Upload now**.

The page only uploads to the repository it shows you. The sign-in itself belongs to Github's tool and can reach your other repositories. To unlink, run `gh auth logout`.

Uploading adds and replaces files. It never deletes files on Github, and it doesn't bring down changes made there. Your film ratings are saved in your browser and are not uploaded.
