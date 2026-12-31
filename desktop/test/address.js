// node test/address.js
const { toUrl } = require("../chrome/content/address.js"), { deepStrictEqual } = require("assert"), S = "https://duckduckgo.com/?q="
for (const [typed, url] of Object.entries({
    "example.org": "https://example.org", " example.org/a b ": S + "example.org%2Fa+b", "http://x": "http://x", "HTTPS://X.org": "HTTPS://X.org", "localhost:8080/a": "http://localhost:8080/a", "192.168.1.1": "http://192.168.1.1", "1.2.3.400": S + "1.2.3.400", "3.14": S + "3.14",
    "cats": S + "cats", "cats & dogs": S + "cats+%26+dogs", "a+b": S + "a%2Bb", "?example.org": S + "example.org", "what is a.b?": S + "what+is+a.b%3F", "javascript:alert(1)": S + "javascript%3Aalert%281%29", "data:text/html,x": S + "data%3Atext%2Fhtml%2Cx",
    "yt cats": "https://www.youtube.com/results?search_query=cats", "yt": S + "yt", "constructor x": S + "constructor+x", "w $& voda": "https://en.wikipedia.org/w/index.php?search=%24%26+voda", "/tmp/a b#1": "file:///tmp/a%20b%231", "háčky.cz": "https://háčky.cz", "about:blank": "about:blank", "about: the cat": S + "about%3A+the+cat", "file.": S + "file." })) deepStrictEqual(toUrl(typed), url, typed)
console.log("ok    what is typed becomes the right address")
