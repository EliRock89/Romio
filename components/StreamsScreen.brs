' StreamsScreen - asks every installed add-on that declares the "stream"
' resource for streams for one title/episode and lists them all.
' Streams with a direct URL are playable on Roku; torrent entries
' (infoHash only) are shown greyed with a NEEDS DEBRID badge and do
' nothing when selected - a Roku can never play a magnet link.
sub init()
    m.titleLbl = m.top.findNode("titleLbl")
    m.status = m.top.findNode("status")
    m.list = m.top.findNode("streamList")
    m.list.observeField("itemSelected", "onItemSelected")
    m.allStreams = []
    m.fetchQueue = []
    m.activeTask = invalid
    m.ref = invalid
end sub

sub takeFocus()
    if m.list.content <> invalid and m.list.content.getChildCount() > 0 then
        m.list.setFocus(true)
    end if
end sub

sub loadStreams()
    ref = m.top.streamRef
    if ref = invalid then return
    m.ref = ref
    m.allStreams = []
    m.list.content = CreateObject("roSGNode", "ContentNode")
    m.titleLbl.text = Text_OrEmpty(ref.title)
    m.status.text = "Asking your add-ons for streams..."
    m.fetchQueue = []
    if m.activeTask <> invalid then
        m.activeTask.control = "stop"
        m.activeTask = invalid
    end if
    addons = Store_GetAddons()
    m.addons = addons
    for i = 0 to addons.Count() - 1
        if Addon_HasResource(addons[i], "stream") then
            url = addons[i].baseUrl + "/stream/" + Text_OrEmpty(ref.type) + "/" + Text_OrEmpty(ref.id) + ".json"
            m.fetchQueue.Push({ addonIndex: i, url: url })
        end if
    end for
    if m.fetchQueue.Count() = 0 then
        m.status.text = "No installed add-on offers streams. Add one (for example Torrentio) in Add-ons."
        return
    end if
    startNextFetch()
end sub

sub startNextFetch()
    if m.activeTask <> invalid then return
    if m.fetchQueue.Count() = 0 then
        finishLoading()
        return
    end if
    job = m.fetchQueue.Shift()
    m.activeJob = job
    task = CreateObject("roSGNode", "HttpTask")
    task.url = job.url
    task.observeField("done", "onFetchDone")
    m.activeTask = task
    task.control = "run"
end sub

sub onFetchDone()
    task = m.activeTask
    job = m.activeJob
    m.activeTask = invalid
    m.activeJob = invalid
    if task <> invalid and job <> invalid and not task.failed then
        parsed = ParseJson(task.response)
        if parsed <> invalid and parsed.streams <> invalid then
            addonName = Text_OrEmpty(m.addons[job.addonIndex].name)
            for each s in parsed.streams
                entry = s
                entry._addonName = addonName
                m.allStreams.Push(entry)
            end for
            renderStreams()
        end if
    end if
    startNextFetch()
end sub

sub finishLoading()
    if m.allStreams.Count() = 0 then
        m.status.text = "No streams found for this title."
    else
        playable = 0
        for each s in m.allStreams
            if Streams_Playable(s) then playable = playable + 1
        end for
        if playable = 0 then
            m.status.text = "Only torrent results - Roku needs direct links. Configure the add-on with Real Debrid."
        else
            m.status.text = ""
        end if
    end if
    renderStreams()
end sub

sub renderStreams()
    root = CreateObject("roSGNode", "ContentNode")
    for each s in m.allStreams
        item = root.CreateChild("ContentNode")
        item.AddField("line1", "string")
        item.AddField("line2", "string")
        item.AddField("playable", "boolean")
        name = Text_OrEmpty(s.name)
        if name = "" then name = Text_OrEmpty(s._addonName)
        item.line1 = name
        item.line2 = Text_FirstLine(Text_OrEmpty(s.title))
        item.playable = Streams_Playable(s)
    end for
    m.list.content = root
    if root.getChildCount() > 0 then m.list.setFocus(true)
end sub

sub onItemSelected()
    idx = m.list.itemSelected
    if idx < 0 or idx >= m.allStreams.Count() then return
    s = m.allStreams[idx]
    if Streams_Playable(s) then
        m.top.playStream = {
            url: s.url
            title: Text_OrEmpty(m.ref.title)
            type: Text_OrEmpty(m.ref.type)
            id: Text_OrEmpty(m.ref.id)
        }
    else
        m.status.text = "That is a torrent - Roku can't play it directly. Configure the add-on with Real Debrid for direct links."
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "back" then
        m.top.goBack = true
        return true
    end if
    return false
end function
