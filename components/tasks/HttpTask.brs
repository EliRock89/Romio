' HttpTask - generic one-shot HTTP GET that runs on a Task thread so the
' render thread never blocks on the network. Set "url", set control="run",
' and observe "done". Read "response" / "httpCode" / "failed" afterwards.
sub init()
    m.top.functionName = "fetchUrl"
end sub

sub fetchUrl()
    url = m.top.url
    result = ""
    code = 0
    failed = true
    if url <> invalid and url <> "" then
        xfer = CreateObject("roUrlTransfer")
        xfer.SetUrl(url)
        xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
        xfer.InitClientCertificates()
        xfer.RetainBodyOnError(true)
        port = CreateObject("roMessagePort")
        xfer.SetMessagePort(port)
        if xfer.AsyncGetToString() then
            msg = Wait(30000, port)
            if msg <> invalid and type(msg) = "roUrlEvent" then
                code = msg.GetResponseCode()
                body = msg.GetString()
                if body <> invalid then result = body
                if code >= 200 and code < 300 then failed = false
            end if
        end if
    end if
    m.top.httpCode = code
    m.top.response = result
    m.top.failed = failed
    m.top.done = true
end sub
