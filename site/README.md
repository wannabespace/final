# final.marrowkit.com

The website of Final: three static pages (`index.html`, `support.html`, `privacy.html`), one stylesheet and two small scripts. No build and no dependency. The one request to another host is `count.js`’s: a page view or a press of a download button, to PostHog in the EU, with no cookie and nothing kept on the device. The policy’s "This website" says what it sends; change the two together.

- **Preview.** `npx serve site` from the repository's root, or any static server that answers `/support` with `support.html`.
- **Publish.** Vercel serves this folder (project `final`, headers in `vercel.json`). `final.wannabespace.com`, its address before, leads here: the App Store links to `/privacy` and `/support`: their addresses stay, and the policy's words change only on purpose.
- **Pictures.** `img/` has the app's real window and the iPhone app's real screen, light and dark, taken in a test window of its own home with stand-in agents. The project, chats and machines in them are made up. The `-s-` ones are for a phone's width.
- **The flag.** `flag.js` waves it once as the page opens and rests on the frame `img/flag.png` holds, which is all there is without a script or under Reduce Motion. A change to `flag()` needs that picture drawn again; `flag-small.png` and `floor.png` are the same cloth, cut for small screens and the foot.
- **Fonts.** Geist and Geist Mono, cut to the characters the pages use, under the SIL Open Font License (`fonts/OFL.txt`). A character outside Latin needs them cut again from `assets/fonts`.
