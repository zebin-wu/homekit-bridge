local hash = require "hash"
local cipher = require "cipher"
local util = require "util"

---Test one-shot hash.digest() and hash.hexdigest().
do
    -- Empty input MD5 & SHA256
    assert(hash.hexdigest("MD5") == "d41d8cd98f00b204e9800998ecf8427e")
    assert(hash.hexdigest("MD5", "") == "d41d8cd98f00b204e9800998ecf8427e")
    assert(hash.hexdigest("MD5", nil, "", nil) == "d41d8cd98f00b204e9800998ecf8427e")
    assert(hash.hexdigest("SHA256") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")

    -- Multi-part input matches concatenated input and streaming API
    local expectedHex = "900150983cd24fb0d6963f7d28e17f72" -- MD5("abc")
    assert(hash.hexdigest("MD5", "abc") == expectedHex)
    assert(hash.hexdigest("MD5", "a", "", nil, "b", "c") == expectedHex)
    assert(hash.digest("MD5", "a", "b", "c") == util.hex2bin(expectedHex))

    local ctx <close> = hash.create("SHA256")
    ctx:update("hello"):update(""):update(" world")
    local streamDigest = ctx:digest()
    assert(hash.digest("SHA256", "hello", "", nil, " world") == streamDigest)

    -- Invalid algorithm or non-string chunk should error cleanly
    assert(pcall(hash.digest, "UNKNOWN", "abc") == false)
    assert(pcall(hash.digest, "MD5", "abc", {}) == false)
    assert(pcall(hash.hexdigest, "MD5", {}) == false)
    assert(pcall(hash.create, "MD5", "") == false)
end

---Test hash context close() and <close> behavior.
do
    local ctx = hash.create("MD5")
    ctx:update("abc")
    assert(ctx:hexdigest() == "900150983cd24fb0d6963f7d28e17f72")
    ctx:close()
    assert(tostring(ctx) == "hash object (closed)")
    assert(pcall(ctx.update, ctx, "x") == false)
    assert(pcall(ctx.digest, ctx) == false)
    assert(pcall(ctx.hexdigest, ctx) == false)
    assert(pcall(ctx.close, ctx) == false)
end

do
    local captured
    do
        local ctx <close> = hash.create("SHA256", "secret")
        captured = ctx
        ctx:update("payload")
        assert(#ctx:digest() == 32)
    end
    assert(tostring(captured) == "hash object (closed)")
    assert(pcall(captured.update, captured, "x") == false)
end

do
    -- Calling close() explicitly on a <close> variable must not double-free on scope exit
    local ctx <close> = hash.create("MD5")
    ctx:close()
end

---Test cipher context close() and <close> behavior.
do
    local key = string.rep("\x01", 16)
    local iv = string.rep("\x02", 16)
    local ctx = cipher.create("AES-128-CBC")
    ctx:setPadding("PKCS7")
    local enc = ctx:process("encrypt", key, iv, "hello world")
    assert(ctx:process("decrypt", key, iv, enc) == "hello world")
    ctx:close()
    assert(tostring(ctx) == "cipher context (closed)")
    assert(pcall(ctx.getKeyLen, ctx) == false)
    assert(pcall(ctx.getIVLen, ctx) == false)
    assert(pcall(ctx.setPadding, ctx, "PKCS7") == false)
    assert(pcall(ctx.process, ctx, "encrypt", key, iv, "hello") == false)
    assert(pcall(ctx.close, ctx) == false)
end

do
    local captured
    do
        local ctx <close> = cipher.create("AES-128-CBC")
        captured = ctx
        assert(ctx:getKeyLen() == 16)
        assert(ctx:getIVLen() == 16)
    end
    assert(tostring(captured) == "cipher context (closed)")
    assert(pcall(captured.getKeyLen, captured) == false)
end

do
    -- Calling close() explicitly on a <close> variable must not double-free on scope exit
    local ctx <close> = cipher.create("AES-128-CBC")
    ctx:close()
end
