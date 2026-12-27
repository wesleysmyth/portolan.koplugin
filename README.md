# The web page of Portolan

https://wesleysmyth.github.io/portolan.koplugin/ draws a year of reading as an old sea chart, from a typed list, an export of Goodreads, StoryGraph, Hardcover, BookWyrm, LibraryThing or Openreads, or the reading statistics of KOReader. The [plugin for KOReader](https://github.com/wesleysmyth/portolan.koplugin) is on the `main` branch.

Plain files, no build step and no packages:

- `core.js`: the drawing, a port of the plugin's Lua code
- `lists.js`: reads exports, packs a list into a link
- `hardcover.js`: reads a library from Hardcover's API after a sign-in there. The button stays hidden as long as `HARDCOVER` in `page.js` is empty
- `statistics.js`: reads KOReader's `statistics.sqlite3`
- `picture.js`: puts drawing and letters together
- `page.js`: everything you can press
- the `.txt` file with the long name: tells search engines that announcements of this page come from its owner ([IndexNow](https://www.indexnow.org/documentation)). It is no secret

Run it with `python3 -m http.server` in this folder. Tests:

```
node --test test/hardcover.mjs test/lists.mjs test/statistics.mjs
```

A book must have the same island here and on an e-reader. `test/dump.lua` draws charts with the plugin's code, `test/same.mjs` draws them again with `core.js` and compares them point for point. In a checkout of `main`:

```
mkdir /tmp/same && luajit path/to/test/dump.lua /tmp/same && node path/to/test/same.mjs /tmp/same
```

Licence: [MIT](https://github.com/wesleysmyth/portolan.koplugin/blob/main/LICENSE). The letters are Noto Serif, under the [SIL Open Font License](fonts/LICENSE).
