# Dee's Kingdom · 小邮箱

A home check-in web app for one family, built around a little red POST mailbox with an NFC tag inside.

- Tap the mailbox with a phone to check in or out, send photo postcards and sticky notes, and see everyone on a shared calendar.
- The host can dress up a date with a festival or party theme. Family members then get a flying invitation letter.

## NFC tag

Write this URL into the NTAG215 inside the mailbox (NFC Tools → 写 → 网址/URL):

```
https://<your-site>/#tap
```

## Deploy

This is a static site: `index.html`, the manifest and the icons. It is served by GitHub Pages from the `main` branch root.
