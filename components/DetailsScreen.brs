' DetailsScreen - shows one title's metadata. For movies, a "Find Streams"
' button; for series, an episode list built from meta.videos (selecting an
' episode asks for that episode's streams). Meta is fetched from the first
' installed add-on that declares the "meta" resource and answers.
sub init()
    m.bg = m.top.findNode("bg")
    m.posterImg = m.top.findNode("posterImg")
    m.titleLbl = m.top.findNode("titleLbl")
    m.metaLine = m.top.findNode("metaLine")
    m.descLbl = m.top.findNode("descLbl")
    m.status = m.top.findNode("status")
    m.streamsBtn = m.top.findNode("streamsBtn")
    m.episodesTitle = m.top.findNode("episodesTitle")
    m.episodes = m.top.findNode("episodes")
    m.streamsBtn.observeField("buttonSelected", "onStreamsBtn")
    m.episodes.observeField("itemSelected", "onEpisodeSelected")
    m.meta = invalid
    m.episodeData = []
    m.candidates = []
    m.activeTask = invalid
end sub

sub takeFocus()
    if m.episodes.visible then
        m.episodes.setFocus(true)
    else if m.streamsBtn.visible then
        m.streamsBtn.setFocus(true)
    end if
end sub

sub loadMeta()
    ref = m.top.metaRef
    if ref = invalid then return
    m.meta = invalid
    m.episodeData = []
    m.titleLbl.text = ""
    m.metaLine.text = ""
    m.descLbl.text = ""
    m.posterImg.uri = ""
    m.bg.uri = ""
    m.streamsBtn.visible = false
    m.episodesTitle.visible = false
    m.episodes.visible = false
    m.status.text = "Loading details..."
    m.ref = ref
    m.candidates = []
    addons = Store_GetAddons()
    for i = 0 to addons.Count() - 1
        if Addon_HasResource(addons[i], "meta") then
            m.candidates.Push(i)
        end if
    end for
    ' Any add-on without a cached manifest might still serve meta; if no
    ' candidate is known, fall back to every installed add-on.
    if m.candidates.Count() = 0 then
        for i = 0 to addons.Count() - 1
            m.candidates.Push(i)
        end for
    end if
    m.addons = addons
    fetchNextCandidate()
end sub

sub fetchNextCandidate()
    if m.activeTask <> invalid then return
    if m.candidates.Count() = 0 then
        if m.meta = invalid then m.status.text = "No details found for this title."
        return
    end if
    idx = m.candidates.Shift()
    m.candidateIndex = idx
    addon = m.addons[idx]
    url = addon.baseUrl + "/meta/" + m.ref.type + "/" + m.ref.id + ".json"
    task = CreateObject("roSGNode", "HttpTask")
    task.url = url
    task.observeField("done", "onMetaDone")
    m.activeTask = task
    task.control = "run"
end sub

sub onMetaDone()
    task = m.activeTask
    m.activeTask = invalid
    if task <> invalid and not task.failed then
        parsed = ParseJson(task.response)
        if parsed <> invalid and parsed.meta <> invalid then
            showMeta(parsed.meta)
            return
        end if
    end if
    fetchNextCandidate()
end sub

sub showMeta(meta as object)
    m.meta = meta
    m.status.text = ""
    m.titleLbl.text = Text_OrEmpty(meta.name)
    parts = []
    year = Text_OrEmpty(meta.year)
    if year = "" then year = Text_OrEmpty(meta.releaseInfo)
    if year <> "" then parts.Push(year)
    runtime = Text_OrEmpty(meta.runtime)
    if runtime <> "" then parts.Push(runtime)
    rating = Text_OrEmpty(meta.imdbRating)
    if rating <> "" then parts.Push("IMDb " + rating)
    genreText = ""
    if meta.genres <> invalid and type(meta.genres) = "roArray" then
        names = []
        for each g in meta.genres
            names.Push(Text_OrEmpty(g))
        end for
        genreText = Text_Join(names, ", ")
    end if
    if genreText <> "" then parts.Push(genreText)
    m.metaLine.text = Text_Join(parts, "   |   ")
    m.descLbl.text = Text_OrEmpty(meta.description)
    poster = Text_OrEmpty(meta.poster)
    m.posterImg.uri = poster
    background = Text_OrEmpty(meta.background)
    if background = "" then background = poster
    m.bg.uri = background
    videos = meta.videos
    if videos <> invalid and type(videos) = "roArray" and videos.Count() > 0 then
        buildEpisodes(videos)
        m.episodesTitle.visible = true
        m.episodes.visible = true
        m.episodes.setFocus(true)
    else
        m.streamsBtn.visible = true
        m.streamsBtn.setFocus(true)
    end if
end sub

sub buildEpisodes(videos as object)
    root = CreateObject("roSGNode", "ContentNode")
    m.episodeData = []
    for each v in videos
        item = root.CreateChild("ContentNode")
        label = ""
        season = Text_OrEmpty(v.season)
        episode = Text_OrEmpty(v.episode)
        if season <> "" and episode <> "" then
            label = "S" + season + " E" + episode + "  -  "
        end if
        label = label + Text_OrEmpty(v.title)
        if label = "" then label = Text_OrEmpty(v.id)
        item.Title = label
        m.episodeData.Push({ id: Text_OrEmpty(v.id), title: Text_OrEmpty(v.title) })
    end for
    m.episodes.content = root
end sub

sub onStreamsBtn()
    if m.meta = invalid then return
    m.top.streamsRequested = {
        type: Text_OrEmpty(m.meta.type)
        id: Text_OrEmpty(m.meta.id)
        title: Text_OrEmpty(m.meta.name)
    }
end sub

sub onEpisodeSelected()
    idx = m.episodes.itemSelected
    if idx < 0 or idx >= m.episodeData.Count() then return
    ep = m.episodeData[idx]
    title = ep.title
    if title = "" and m.meta <> invalid then title = Text_OrEmpty(m.meta.name)
    m.top.streamsRequested = {
        type: "series"
        id: ep.id
        title: title
    }
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "back" then
        m.top.goBack = true
        return true
    end if
    return false
end function
