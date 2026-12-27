// Turns uBlock Origin's scriptlets and stand-in files into the one file that the adblock crate reads.
// node tools/ublock.mjs <folder with the uBlock source> > assets/ublock.json
import { readFileSync } from "node:fs"
import { resolve } from "node:path"
import { pathToFileURL } from "node:url"
const root = resolve(process.argv[2]), load = file => import(pathToFileURL(`${root}/src/js/${file}`))
const { builtinScriptlets } = await load("resources/scriptlets.js"), { default: files } = await load("redirect-resources.js")
const types = { js: "application/javascript", css: "text/css", gif: "image/gif", png: "image/png", mp3: "audio/mp3", mp4: "video/mp4", html: "text/html", txt: "text/plain", json: "application/json", xml: "text/xml" }
const list = v => v === undefined ? [] : [v].flat()
const scripts = builtinScriptlets.map(s => ({
    name: s.name, aliases: list(s.aliases), kind: { mime: s.name.endsWith(".fn") ? "fn/javascript" : "application/javascript" },
    content: Buffer.from(s.fn.toString()).toString("base64"), dependencies: list(s.dependencies), permission: s.requiresTrust ? 1 : 0 }))
const stand = [...files].filter(([name, p]) => !p.params && types[name.split(".").pop()]).map(([name, p]) => ({
    name, aliases: list(p.alias), kind: { mime: types[name.split(".").pop()] }, content: readFileSync(`${root}/src/web_accessible_resources/${name}`).toString("base64") }))
process.stdout.write(JSON.stringify([...scripts, ...stand]))
