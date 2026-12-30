' ApiTask - generic one-shot HTTP request (GET, or POST with a JSON body)
' that runs on a Task thread so the render thread never blocks on the
' network. Used for the Stremio account API (api.strem.io) and the
' Stremio Link service (link.stremio.com). Set "url" (and "method"/"body"
' for POST), set control="run", observe "done", then read
' "response" / "httpCode" / "failed".
sub init()
    m.top.functionName = "runRequest"
end sub

sub runRequest()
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
        started = false
        if m.top.method = "POST" then
            xfer.AddHeader("Content-Type", "application/json")
            body = m.top.body
            if body = invalid then body = ""
            started = xfer.AsyncPostFromString(body)
        else
            started = xfer.AsyncGetToString()
        end if
        if started then
            msg = Wait(30000, port)
            if msg <> invalid and type(msg) = "roUrlEvent" then
                code = msg.GetResponseCode()
                respBody = msg.GetString()
                if respBody <> invalid then result = respBody
                if code >= 200 and code < 300 then failed = false
            end if
        end if
    end if
    m.top.httpCode = code
    m.top.response = result
    m.top.failed = failed
    m.top.done = true
end sub
