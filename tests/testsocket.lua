local core = require "core"
local socket = require "socket"
local netif = require "netif"

local function fillStr(n, fill)
    fill = fill or "0123456789"
    local s = ""
    while #s < n - #fill do
        s = s .. fill
    end
    return s .. fill:sub(0, n - #s)
end

local function bindEphemeral(sock, addr)
    sock:bind(addr, 0)
    local _, port = sock:getsockname()
    assert(port > 0 and port <= 65535)
    return port
end

---Test socket.create() with valid parameters.
for _, type in ipairs({"TCP", "UDP"}) do
    for _, domain in ipairs({"IPV4", "IPV6"}) do
        local sock <close> = socket.create(type, domain)
    end
end

---Test socket.create() with invalid type.
do
    local success = pcall(socket.create, nil, "IPV4")
    assert(success == false)
end

---Test socket.create() with invalid address family.
do
    local success = pcall(socket.create, "TCP", nil)
    assert(success == false)
end

---Test calling socket.destroy() twice.
do
    local sock = socket.create("TCP", "IPV4")
    sock:destroy()
    local success = pcall(sock.destroy, sock)
    assert(success == false)
end

---Test socket.destroy() with a <close> socket.
do
    local sock <close> = socket.create("TCP", "IPV4")
    sock:destroy()
end

---Test socket.bind() with valid parameters.
for _, addr in ipairs({"127.0.0.1", "0.0.0.0"}) do
    for _, port in ipairs({0, 8888, 65535}) do
        local sock <close> = socket.create("TCP", "IPV4")
        sock:bind(addr, port)
    end
end

---Test socket.bind() with invalid address.
do
    local sock <close> = socket.create("TCP", "IPV4")
    for _, addr in ipairs({"", "1"}) do
        local success, result = pcall(sock.bind, sock, addr, 0)
        assert(success == false)
    end
end

---Test socket.bind() with invalid port.
do
    local sock <close> = socket.create("TCP", "IPV4")
    for _, port in ipairs({-1, 65536}) do
        local success, error = pcall(sock.bind, sock, "0.0.0.0", port)
        assert(success == false)
    end
end

---Test socket.getsockname().
do
    local sock <close> = socket.create("UDP", "IPV4")
    sock:bind("127.0.0.1", 0)
    local addr, port = sock:getsockname()
    assert(addr == "127.0.0.1")
    assert(port > 0 and port <= 65535)
end

---Test socket.bindif() rejects a netif object.
do
    local loopback = netif.find("lo")
    local sock <close> = socket.create("UDP", "IPV4")
    local success = pcall(sock.bindif, sock, loopback)
    assert(success == false)
end

---Test socket.bindif() with an interface name.
do
    local sock <close> = socket.create("UDP", "IPV4")
    sock:bindif("lo")
end

---Test socket.bindif() with invalid argument.
do
    local sock <close> = socket.create("UDP", "IPV4")
    local success = pcall(sock.bindif, sock, {})
    assert(success == false)
end

---Test socket.reuseaddr().
do
    local sock1 <close> = socket.create("UDP", "IPV4")
    local sock2 <close> = socket.create("UDP", "IPV4")
    sock1:reuseaddr()
    sock2:reuseaddr()
    local port = bindEphemeral(sock1, "127.0.0.1")
    sock2:bind("127.0.0.1", port)
end

---Test UDP socket echo
do
    local server = socket.create("UDP", "IPV4")
    local port = bindEphemeral(server, "127.0.0.1")
    core.createTimer(function ()
        while true do
            local msg, addr, port = server:recvfrom(1024)
            if #msg == 0 then
                server:destroy()
                return
            end
            assert(server:sendto(msg, addr, port) == #msg)
        end
    end):start(0)
    local client <close> = socket.create("UDP", "IPV4")
    client:connect("127.0.0.1", port)
    for i = 1, 100, 1 do
        local msg = fillStr(1024)
        assert(client:send(msg) == #msg)
        assert(client:recv(1024) == msg)
    end
    assert(client:send("") == 0)
end

---Test TCP socket echo
do
    local listener = socket.create("TCP", "IPV4")
    local port = bindEphemeral(listener, "127.0.0.1")
    listener:listen(1024)
    core.createTimer(function ()
        while true do
            local server = listener:accept()
            while true do
                local msg = server:recv(1024)
                if #msg == 0 then
                    server:destroy()
                    return
                end
                assert(server:send(msg) == #msg)
            end
        end
    end):start(0)
    local client <close> = socket.create("TCP", "IPV4")
    client:connect("127.0.0.1", port)
    for i = 1, 5, 1 do
        local msg = fillStr(1024)
        assert(client:send(msg) == #msg)
        assert(client:recv(1024) == msg)
    end
    assert(client:send("") == 0)
end

---Test invalid maxlen for recv/recvfrom.
do
    local sock <close> = socket.create("UDP", "IPV4")
    bindEphemeral(sock, "127.0.0.1")
    for _, maxlen in ipairs({0, -1}) do
        assert(pcall(sock.recv, sock, maxlen) == false)
        assert(pcall(sock.recvfrom, sock, maxlen) == false)
    end
end

---Test varying and oversized maxlen on reusable UDP receive buffer.
do
    local server <close> = socket.create("UDP", "IPV4")
    local port = bindEphemeral(server, "127.0.0.1")
    local client <close> = socket.create("UDP", "IPV4")
    client:connect("127.0.0.1", port)

    local cases = {
        { size = 32, maxlen = 64 },
        { size = 512, maxlen = 1024 },
        { size = 32, maxlen = 64 },
        { size = 3072, maxlen = 4096 },
        { size = 256, maxlen = 512 },
    }
    local done = core.createMQ(1)
    core.createTimer(function ()
        for _, tc in ipairs(cases) do
            local msg, addr, rport = server:recvfrom(tc.maxlen)
            assert(#msg == tc.size)
            assert(server:sendto(msg, addr, rport) == #msg)
        end
        done:send(true)
    end):start(0)

    for _, tc in ipairs(cases) do
        local msg = fillStr(tc.size)
        assert(client:send(msg) == #msg)
        assert(client:recv(tc.maxlen) == msg)
    end
    assert(done:recv() == true)
end

---Test concurrent recv on the same socket fails without corrupting pending receive.
do
    local server <close> = socket.create("UDP", "IPV4")
    local port = bindEphemeral(server, "127.0.0.1")
    local client <close> = socket.create("UDP", "IPV4")
    client:connect("127.0.0.1", port)

    local done = core.createMQ(1)
    core.createTimer(function ()
        local msg = server:recvfrom(128)
        done:send(msg)
    end):start(0)

    core.sleep(10)
    assert(pcall(server.recvfrom, server, 4096) == false)

    local payload = fillStr(64)
    assert(client:send(payload) == #payload)
    assert(done:recv() == payload)
end
