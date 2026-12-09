# Reads "od -An -v -tu1" output of a binary AndroidManifest.xml (AXML) on stdin
# and prints the <manifest package="..."> value. Prints nothing on any failure.
# Plain POSIX awk (busybox awk compatible); only ASCII package names matter.

function u16(o) { return b[o] + 256 * b[o + 1] }
function u32(o) { return b[o] + 256 * (b[o + 1] + 256 * (b[o + 2] + 256 * b[o + 3])) }

# string #i of the string pool
function str(i,    off, p, n, k, s, c, hi) {
    if (i < 0 || i >= sCount) return ""
    off = sStart + u32(sTab + 4 * i)
    s = ""
    if (utf8) {
        p = off
        n = b[p]; if (n >= 128) p++            # UTF-16 length (1 or 2 bytes), skipped
        p++
        n = b[p]
        if (n >= 128) { n = (n - 128) * 256 + b[p + 1]; p++ }   # byte length
        p++
        for (k = 0; k < n; k++) { c = b[p + k]; s = s ((c >= 32 && c < 127) ? sprintf("%c", c) : "?") }
    } else {
        p = off
        n = u16(p); p += 2
        if (n >= 32768) { n = (n - 32768) * 65536 + u16(p); p += 2 }
        for (k = 0; k < n; k++) {
            c = u16(p + 2 * k)
            s = s ((c >= 32 && c < 127) ? sprintf("%c", c) : "?")
        }
    }
    return s
}

{ for (i = 1; i <= NF; i++) b[n++] = $i + 0 }

END {
    if (n < 40 || u16(0) != 3) exit
    pos = 8
    while (pos + 8 <= n) {
        type = u16(pos); hsz = u16(pos + 2); sz = u32(pos + 4)
        if (sz < 8) exit
        if (type == 1) {                         # string pool
            sCount = u32(pos + 8)
            utf8 = (int(u32(pos + 16) / 256) % 2 == 1)
            sStart = pos + u32(pos + 20)
            sTab = pos + hsz
        } else if (type == 258) {                # first start-element = <manifest>
            if (sCount == "") exit
            if (str(u32(pos + 20)) != "manifest") exit
            aOff = pos + 16 + u16(pos + 24)
            aSize = u16(pos + 26)
            aCnt = u16(pos + 28)
            if (aSize < 20) exit
            for (a = 0; a < aCnt; a++) {
                q = aOff + a * aSize
                if (str(u32(q + 4)) == "package") {
                    raw = u32(q + 8)
                    v = (raw != 4294967295) ? str(raw) : ((b[q + 15] == 3) ? str(u32(q + 16)) : "")
                    if (v != "") print v
                    exit
                }
            }
            exit
        }
        pos += sz
    }
}
