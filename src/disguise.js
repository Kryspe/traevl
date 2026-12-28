// Makes this computer harder to recognise: what a site measures comes out a little different on every site and after every
// start, too little to be seen or heard. Flat colours and small pieces stay exact, because pages read colours that way.
// shortcut: workers that a site loads from a file, and not from a text in the page, still see the real ones; needs a patched engine
(() => {
    const above = location.ancestorOrigins, owner = above?.length ? above[above.length - 1] : location.origin
    const host = owner.replace(/^.*:\/\//, "").replace(/:\d+$/, "")
    if (ALLOWED.some(site => host === site || host.endsWith("." + site))) return
    let start = 2166136261
    for (const letter of SEED + host) start = Math.imul(start ^ letter.codePointAt(0), 16777619)
    dress(window, start)

    // `scope` is a page, a frame that its page has just made, or a worker, which gets this function as text
    function dress(scope, seed) {
        const { apply, construct, getOwnPropertyDescriptor, defineProperty } = Reflect, { imul } = Math
        const page = scope.CanvasRenderingContext2D?.prototype, off = scope.OffscreenCanvasRenderingContext2D?.prototype
        const { toString } = scope.Function.prototype
        try { const before = apply(toString, seed, [seed]); if (before.real) return before } catch { }    // twice would undo itself
        const mix = n => { n = imul(n ^ n >>> 15 ^ seed, 2246822519); n = imul(n ^ n >>> 13, 3266489917); return (n ^ n >>> 16) >>> 0 }

        // A proxy forgets its name when a page asks how it is written, and pages that look for robots do ask, also with the
        // functions of a frame. So the answer comes from the function behind it. `kin` are the frames and the page around them
        const me = { real: new WeakMap(), kin: [] }, behind = f => { for (const { real } of [me, ...me.kin]) if (real.has(f)) return real.get(f); return f }
        const hide = (real, how) => { const shown = new Proxy(real, how); me.real.set(shown, real); return shown }
        const wrap = (of, name, how) => {
            const was = of && getOwnPropertyDescriptor(of, name)
            if (!was) return
            const part = was.value ? "value" : "get"
            was[part] = hide(was[part], { apply: how })
            defineProperty(of, name, was)
        }
        wrap(scope.Function.prototype, "toString", (how, self, args) => self === seed && args[0] === seed ? me : apply(how, behind(self), args))

        const small = 256, large = 4096 * 4096
        // from the right, so that every pixel is compared with a neighbour that hasn't changed yet
        const stir = (data, width, left = 0, top = 0) => {
            if (data?.BYTES_PER_ELEMENT !== 1) return
            for (let at = data.length - 4; at > 0; at -= 4) {
                const x = at / 4 % width
                if (!x || !data[at + 3] || data[at] === data[at - 4] && data[at + 1] === data[at - 3] && data[at + 2] === data[at - 2] && data[at + 3] === data[at - 1]) continue
                const dice = mix(imul(x + left, 73856093) ^ imul((at / 4 - x) / width + top, 19349663))
                if (!(dice & 3)) data[at + (dice >>> 2) % 3] ^= 1
            }
        }
        const reads = [page?.getImageData, off?.getImageData]
        const read = (how, self, args) => {
            const image = apply(how, self, args)
            if (image.width * image.height > small) stir(image.data, image.width, args[0] | 0, args[1] | 0)
            return image
        }
        wrap(page, "getImageData", read)
        wrap(off, "getImageData", read)
        const save = (how, self, args) => {
            const { width, height } = self
            let copy = self
            if (width * height > small && width * height <= large) try {
                const shown = "toBlob" in self
                copy = shown ? scope.document.createElementNS("http://www.w3.org/1999/xhtml", "canvas") : new scope.OffscreenCanvas(width, height)
                copy.width = width; copy.height = height
                const paper = copy.getContext("2d")
                paper.drawImage(self, 0, 0)
                const image = apply(reads[shown ? 0 : 1], paper, [0, 0, width, height])
                stir(image.data, width)
                paper.putImageData(image, 0, 0)
            } catch { copy = self }     // it holds pictures of other sites: the engine refuses it in its own words
            return apply(how, copy, args)
        }
        wrap(scope.HTMLCanvasElement?.prototype, "toDataURL", save)
        wrap(scope.HTMLCanvasElement?.prototype, "toBlob", save)
        wrap(scope.OffscreenCanvas?.prototype, "convertToBlob", save)

        // "AMD Radeon 890M Graphics (radeonsi, strix1, LLVM 21.1, 7.3.10-1-cachyos)" says far too much
        const card = name => {
            const kind = [[/nvidia|geforce|nouveau/i, "NVIDIA, NVIDIA GeForce GTX 980"], [/amd|radeon/i, "AMD, AMD Radeon Graphics"], [/intel/i, "Intel, Mesa Intel(R) Graphics"]].find(k => k[0].test(name))
            return `ANGLE (${kind ? kind[1] : "Mesa, llvmpipe"}, OpenGL 4.6)`
        }
        for (const kind of [scope.WebGLRenderingContext?.prototype, scope.WebGL2RenderingContext?.prototype]) {
            wrap(kind, "getParameter", (how, self, args) => {
                const value = apply(how, self, args)
                return args[0] === 37446 && typeof value === "string" ? card(value) : value     // UNMASKED_RENDERER_WEBGL
            })
            // only what is on the canvas: programs that calculate with the card read from buffers of their own
            wrap(kind, "readPixels", (how, self, args) => {
                const shown = self.getParameter(self.FRAMEBUFFER_BINDING) === null
                apply(how, self, args)
                if (shown && args[4] === self.RGBA && args[2] * args[3] > small && args[6]?.length === args[2] * args[3] * 4) stir(args[6], args[2], args[0], args[1])
            })
        }

        const heard = new WeakSet(), quieter = 1 - (mix(1) % 1000 + 1) / 1e7
        const hush = sound => {
            if (!sound || heard.has(sound)) return sound
            heard.add(sound)
            for (let i = 0; i < sound.numberOfChannels; i++) { const wave = sound.getChannelData(i); for (let k = 0; k < wave.length; k++) wave[k] *= quieter }
            return sound
        }
        wrap(scope.OfflineAudioContext?.prototype, "startRendering", (how, self, args) => apply(how, self, args).then(hush))
        wrap(scope.OfflineAudioCompletionEvent?.prototype, "renderedBuffer", (how, self, args) => hush(apply(how, self, args)))

        // the charge and the time left are the same on two sites at the same moment
        for (const [name, value] of [["level", 1], ["charging", true], ["chargingTime", 0], ["dischargingTime", Infinity]]) wrap(scope.BatteryManager?.prototype, name, () => value)
        // the free space differs in private windows. Chrome says this too
        wrap(scope.StorageManager?.prototype, "estimate", (how, self, args) => apply(how, self, args).then(room => ({ ...room, quota: room.usage + 10 * 2 ** 30 })))
        if (scope.document) for (const [name, inner] of [["outerWidth", "innerWidth"], ["outerHeight", "innerHeight"]]) {
            const real = getOwnPropertyDescriptor(scope, inner)?.get
            if (real) wrap(scope, name, () => apply(real, scope, []))
        }

        // a frame can be used before scripts of ours come to it
        const frame = (how, self, args) => {
            const inner = apply(how, self, args)
            try {
                const its = inner?.defaultView ?? inner, other = its?.document && dress(its, seed)
                if (other && other !== me && !me.kin.includes(other)) { me.kin.push(other); other.kin.push(me) }
            } catch { }     // of another site: it gets its own
            return inner
        }
        for (const kind of [scope.HTMLIFrameElement?.prototype, scope.HTMLObjectElement?.prototype]) { wrap(kind, "contentWindow", frame); wrap(kind, "contentDocument", frame) }

        // a worker made from a text: this function is put before it
        const { URL, Blob, Worker } = scope, texts = new Map()
        if (!URL?.createObjectURL || !Worker) return me
        const { createObjectURL, revokeObjectURL } = URL
        let sealer
        wrap(URL, "createObjectURL", (how, self, args) => { const url = apply(how, self, args); if (args[0] instanceof Blob && /^$|javascript/.test(args[0].type)) texts.set(url, args[0]); return url })
        wrap(URL, "revokeObjectURL", (how, self, args) => { texts.delete(String(args[0])); return apply(how, self, args) })
        const worker = hide(Worker, { construct(kind, args, as) {
            const text = texts.get(String(args[0]))
            if (!text) return construct(kind, args, as)
            const url = apply(createObjectURL, URL, [new Blob([`try { (${dress})(self, ${seed}) } catch { }\n`, text], { type: "text/javascript" })])
            // Cloudflare's check seals its addresses (Trusted Types) and its worker never starts with a plain one, so it gets a sealed one too
            const seal = () => (sealer ??= scope.trustedTypes.createPolicy("w" + mix(2), { createScriptURL: url => url })).createScriptURL(url)
            try { return construct(kind, [scope.trustedTypes?.isScriptURL(args[0]) ? seal() : url, ...args.slice(1)], as) } catch { return construct(kind, args, as) } finally { apply(revokeObjectURL, URL, [url]) }
        } })
        defineProperty(scope, "Worker", { ...getOwnPropertyDescriptor(scope, "Worker"), value: worker })
        return me
    }
})()
