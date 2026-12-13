local suites = {
    "testcore",
    "testcrypto",
    "testsocket",
    "teststream",
    "testnvs",
    "testmiioprotocol",
}

local function runSuite(s)
    require(s)
end
for i, suite in ipairs(suites) do
    runSuite(suite)
end
