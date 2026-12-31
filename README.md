# Portolan, the web page

**Your reading year as an old sea chart.** Every book is an island, and more pages make more land.

[![A made-up year of classics as a sea chart: nine islands with mountains, woods and dotted routes, a ship, a whale, a sea serpent and a compass rose](social.png)](https://wesleysmyth.github.io/portolan.koplugin/)

**[Draw your own chart](https://wesleysmyth.github.io/portolan.koplugin/)** in the browser. It is free, needs no account, and your files are read on your own device and not sent anywhere. Type your books, or open one of these:

- the export of [Goodreads](https://wesleysmyth.github.io/portolan.koplugin/goodreads/), [StoryGraph](https://wesleysmyth.github.io/portolan.koplugin/storygraph/), [Libby](https://wesleysmyth.github.io/portolan.koplugin/libby/), [BookOrbit](https://wesleysmyth.github.io/portolan.koplugin/bookorbit/), Hardcover, BookWyrm, LibraryThing or Openreads
- the reading history that Amazon sends for a [Kindle](https://wesleysmyth.github.io/portolan.koplugin/kindle/), or the database of a [Kobo](https://wesleysmyth.github.io/portolan.koplugin/kobo/)
- the backup of [Readest](https://wesleysmyth.github.io/portolan.koplugin/readest/), the reading statistics of KOReader, or the history of an [Xteink](https://wesleysmyth.github.io/portolan.koplugin/xteink/) with CrossPoint or Licorice

**Do you read with KOReader?** Then your e-reader can draw the chart itself and show it while it sleeps: [the plugin](https://github.com/wesleysmyth/portolan.koplugin) is on the `main` branch, with a photo of it on a Kobo.

This branch, `gh-pages`, is the source of the web page.

## The files

Plain files, no build step and no packages:

- `core.js`: the drawing, a port of the plugin's Lua code
- `emblems.js`: the twenty small symbols, one for each kind of book, a port as well
- `kinds.js`: finds the kind of a book in its keywords, a port of the plugin's table
- `lists.js`: reads exports, packs a list into a link
- `hardcover.js`: reads a library from Hardcover's API after a sign-in there. The button stays hidden as long as `HARDCOVER` in `page.js` is empty
- `database.js`: reads tables of a SQLite file
- `readest.js`: reads a backup of [Readest](https://github.com/readest/readest): the status of each book and the time spent on each page, which it keeps as KOReader does, so `statistics.js` makes the years. Written after the source code of version 0.12.36, and checked with a made-up library packed with zip.js, as Readest does it on the web. Not yet tried with the backup of a real one
- `statistics.js`: reads KOReader's `statistics.sqlite3`
- `kobo.js`: reads `KoboReader.sqlite`, the database of a Kobo without KOReader. It opens the tables `content` and `Event`, not the one with the login. Checked against two real databases from 2016 whose books had been deleted, and against what others wrote about newer ones. If your chart looks wrong, please [tell me](https://github.com/wesleysmyth/portolan.koplugin/issues), but don't attach the file: your login is in it
- `zip.js`: opens single files in a zip file
- `kindle.js`: reads the `Kindle.zip` that Amazon sends to people who request their data. It opens the tables with reading sessions, finished books, authors and documents sent to the Kindle, nothing else. Checked against one real table of sessions with an independent program, and against what others wrote about the rest. Nobody has told us yet how a complete one went, so [please do](https://github.com/wesleysmyth/portolan.koplugin/issues), but don't attach the file: it says a lot about you
- `libby.js`: reads the timeline of the library app Libby. A loan counts as a book on the day it was returned or ran out. Written after one real export and what others wrote about theirs, because Libby doesn't describe the file
- `bookorbit.js`: reads the history and the timeline that [BookOrbit](https://github.com/bookorbit/bookorbit) exports, one of them or both. Written after its source code, and checked with files that the export code of version 3.14.0 wrote from made-up books. Not yet tried with the files of a real library
- `crosspoint.js`: reads `reading_sessions.jsonl`, which [CrossPoint](https://github.com/crosspoint-reader/crosspoint-reader) writes since 2.1.0. Written after its source code. Version 2.1.0 itself wrote the lines of one test, in an emulator. Not yet tried with the file of a real reader
- `licorice.js`: reads the link that our app for [Licorice](https://www.xteink.com), Xteink's own system, shows as a code and writes into a file: titles, authors, minutes and days
- `xteink/app/`: that app. `xteink/portolan.xtapp` is the same, packed with `xtpack.py` of [touch-licorice-apps](https://github.com/omer-faruq-xteink/touch-licorice-apps) (MIT). It ran on an emulated X4 Classic with Licorice 20261124. A test copy that counts each second as twenty handed over a book that was opened there. Not yet seen on a real reader
- `bmp.js`: writes the sleep picture for CrossPoint, in the four greys of the panel. Checked with CrossPoint’s own code for opening pictures, and point for point on the screens of an emulated X3 and X4. Xteink’s own system Licorice shows it as well, on an emulated X4 Classic. Not yet seen on a real reader
- `bookorbit/`, `goodreads/`, `kindle/`, `kobo/`, `libby/`, `readest/`, `storygraph/`: guides for people who look for their year in review. No scripts in them. Their titles name the year, so they need a new one each December
- `xteink/`: a guide to the sleep picture
- `public-domain-2027/`: 17 books of 1931 as a chart, with links over the islands. Drawn with the same engine, no scripts in it
- `picture.js`: puts drawing and letters together
- `page.js`: everything you can press
- the `.txt` file with the long name: tells search engines that announcements of this page come from its owner ([IndexNow](https://www.indexnow.org/documentation)). It is no secret

The content security policy in `index.html` lets the page talk to Hardcover's API and to nobody else.

## Run and test it

Run it with `python3 -m http.server` in this folder. Tests:

```
node --test test/bmp.mjs test/bookorbit.mjs test/crosspoint.mjs test/emblems.mjs test/hardcover.mjs test/kindle.mjs test/kinds.mjs test/kobo.mjs test/libby.mjs test/licorice.mjs test/lists.mjs test/readest.mjs test/statistics.mjs
```

The app has tests of its own. They need Lua, best 5.5 built with `-DLUA_32BITS=1` like the one on the reader, and are left out without it:

```
LUA=path/to/lua node --test test/app.mjs
```

A book must have the same island here and on an e-reader. `test/dump.lua` draws charts with the plugin's code, `test/same.mjs` draws them again with `core.js` and compares them point for point. In a checkout of `main`:

```
mkdir /tmp/same && luajit path/to/test/dump.lua /tmp/same && node path/to/test/same.mjs /tmp/same
```

Licence: [MIT](https://github.com/wesleysmyth/portolan.koplugin/blob/main/LICENSE). The letters are Noto Serif, under the [SIL Open Font License](fonts/LICENSE).
