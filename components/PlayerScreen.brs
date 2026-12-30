' PlayerScreen - fullscreen Video node playback of one direct stream URL.
' Before starting, it makes a best-effort attempt to fetch subtitles for
' the title from any installed add-on that declares the "subtitles"
' resource; a subtitle failure never blocks playback.
sub init()
    m.video = m.top.findNode("player")
    m.msg = m.top.findNode("msg")
    m.video.observeField("state", "onVideoState")
    m.data = invalid
    m.subTask = invalid
end sub

sub takeFocus()
    m.video.setFocus(true)
end sub

sub startPlayback()
    data = m.top.playData
    if data = invalid or data.url = invalid or data.url = "" then return
    m.data = data
    m.msg.visible = false
    ' Look for a subtitles-capable add-on; if none, play immediately.
    subUrl = ""
    addons = Store_GetAddons()
    for i = 0 to addons.Count() - 1
        if Addon_HasResource(addons[i], "subtitles") then
            subUrl = addons[i].baseUrl + "/subtitles/" + Text_OrEmpty(data.type) + "/" + Text_OrEmpty(data.id) + ".json"
            exit for
        end if
    end for
    if subUrl = "" then
        playWithSubtitle("")
        return
    end if
    task = CreateObject("roSGNode", "HttpTask")
    task.url = subUrl
    task.observeField("done", "onSubtitlesDone")
    m.subTask = task
    task.control = "run"
end sub

sub onSubtitlesDone()
    task = m.subTask
    m.subTask = invalid
    chosen = ""
    if task <> invalid and not task.failed then
        parsed = ParseJson(task.response)
        if parsed <> invalid and parsed.subtitles <> invalid then
            chosen = pickSubtitle(parsed.subtitles)
        end if
    end if
    playWithSubtitle(chosen)
end sub

function pickSubtitle(subtitles as object) as string
    firstUrl = ""
    for each s in subtitles
        u = Text_OrEmpty(s.url)
        if u <> "" then
            if firstUrl = "" then firstUrl = u
            lang = LCase(Text_OrEmpty(s.lang))
            if lang = "eng" or lang = "en" or lang = "english" then return u
        end if
    end for
    return firstUrl
end function

sub playWithSubtitle(subtitleUrl as string)
    if m.data = invalid then return
    content = CreateObject("roSGNode", "ContentNode")
    content.Url = m.data.url
    content.Title = Text_OrEmpty(m.data.title)
    content.StreamFormat = streamFormatFor(m.data.url)
    if subtitleUrl <> "" then
        content.SubtitleConfig = { TrackName: subtitleUrl }
    end if
    m.video.content = content
    m.video.control = "play"
    m.video.setFocus(true)
end sub

function streamFormatFor(url as string) as string
    u = LCase(url)
    if Instr(1, u, ".m3u8") > 0 then return "hls"
    if Instr(1, u, ".mpd") > 0 then return "dash"
    if Instr(1, u, ".mkv") > 0 then return "mkv"
    return "mp4"
end function

sub onVideoState()
    state = m.video.state
    if state = "finished" then
        m.top.goBack = true
    else if state = "error" then
        m.msg.text = "Playback error - this link could not be played."
        m.msg.visible = true
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "back" then
        m.video.control = "stop"
        m.top.goBack = true
        return true
    end if
    return false
end function
