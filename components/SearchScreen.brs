' SearchScreen - queries every installed add-on catalog that declares
' search support (Cinemeta's do) and shows all results in a single row.
sub init()
    m.kb = m.top.findNode("kb")
    m.searchBtn = m.top.findNode("searchBtn")
    m.status = m.top.findNode("status")
    m.results = m.top.findNode("results")
    m.searchBtn.observeField("buttonSelected", "onSearchBtn")
    m.results.observeField("rowItemSelected", "onItemSelected")
    m.resultData = []
    m.fetchQueue = []
    m.activeTask = invalid
    m.activeJob = invalid
end sub

sub takeFocus()
    m.kb.setFocus(true)
end sub

sub onSearchBtn()
    query = ""
    textBox = m.kb.textEditBox
    if textBox <> invalid then query = Text_Trim(textBox.text)
    if query = "" then
        m.status.text = "Type something to search for first."
        return
    end if
    m.resultData = []
    root = CreateObject("roSGNode", "ContentNode")
    rowNode = root.CreateChild("ContentNode")
    rowNode.Title = "Results"
    m.results.content = root
    m.resultRow = rowNode
    m.fetchQueue = []
    if m.activeTask <> invalid then
        m.activeTask.control = "stop"
        m.activeTask = invalid
        m.activeJob = invalid
    end if
    addons = Store_GetAddons()
    m.addons = addons
    for i = 0 to addons.Count() - 1
        catalogs = Addon_Catalogs(addons[i])
        for c = 0 to catalogs.Count() - 1
            cat = catalogs[c]
            if Catalog_SupportsSearch(cat) then
                url = addons[i].baseUrl + "/catalog/" + Text_OrEmpty(cat.type) + "/" + Text_OrEmpty(cat.id) + "/search=" + Url_Escape(query) + ".json"
                m.fetchQueue.Push({ addonIndex: i, url: url })
            end if
        end for
    end for
    if m.fetchQueue.Count() = 0 then
        m.status.text = "No installed add-on supports search."
        return
    end if
    m.status.text = "Searching..."
    startNextFetch()
end sub

sub startNextFetch()
    if m.activeTask <> invalid then return
    if m.fetchQueue.Count() = 0 then
        if m.resultData.Count() = 0 then
            m.status.text = "No results."
        else
            m.status.text = ""
        end if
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
    m.activeTask = invalid
    m.activeJob = invalid
    if task <> invalid and not task.failed then
        parsed = ParseJson(task.response)
        if parsed <> invalid and parsed.metas <> invalid then
            for each meta in parsed.metas
                item = m.resultRow.CreateChild("ContentNode")
                item.Title = Text_OrEmpty(meta.name)
                poster = Text_OrEmpty(meta.poster)
                item.HDPosterUrl = poster
                item.SDPosterUrl = poster
                m.resultData.Push({ id: Text_OrEmpty(meta.id), type: Text_OrEmpty(meta.type) })
            end for
        end if
    end if
    startNextFetch()
end sub

sub onItemSelected()
    idx = m.results.rowItemSelected
    if idx = invalid or idx.Count() < 2 then return
    col = idx[1]
    if col < 0 or col >= m.resultData.Count() then return
    m.top.selectedMeta = m.resultData[col]
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" then
        m.top.goBack = true
        return true
    end if
    fc = m.top.focusedChild
    if fc = invalid then return false
    if fc.id = "kb" and key = "down" then
        m.searchBtn.setFocus(true)
        return true
    else if fc.id = "searchBtn" then
        if key = "up" then
            m.kb.setFocus(true)
            return true
        else if key = "down" then
            if m.resultData.Count() > 0 then
                m.results.setFocus(true)
                return true
            end if
        end if
    else if fc.id = "results" and key = "up" then
        m.searchBtn.setFocus(true)
        return true
    end if
    return false
end function
