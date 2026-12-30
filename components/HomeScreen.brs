' HomeScreen - one RowList row per add-on catalog, plus (when signed in)
' the account's Continue Watching and Library rows first.
'
' Add-on source: when a Stremio authKey is stored, the add-ons come from
' the account (POST api.strem.io/api/addonCollectionGet) and the library
' from the datastore; otherwise the local add-on list from the registry
' is used, exactly as in v1. See docs/stremio-account-research.md.
'
' Network work is serialized through a small queue (one task at a time)
' so rows always appear in a deterministic order and nothing blocks
' the UI.
sub init()
    m.rows = m.top.findNode("rows")
    m.status = m.top.findNode("status")
    m.searchBtn = m.top.findNode("searchBtn")
    m.accountBtn = m.top.findNode("accountBtn")
    m.addonsBtn = m.top.findNode("addonsBtn")
    appInfo = CreateObject("roAppInfo")
    m.top.findNode("titleLabel").text = appInfo.GetTitle()
    m.searchBtn.observeField("buttonSelected", "onSearchBtn")
    m.accountBtn.observeField("buttonSelected", "onAccountBtn")
    m.addonsBtn.observeField("buttonSelected", "onAddonsBtn")
    m.rows.observeField("rowItemSelected", "onItemSelected")
    m.addons = []
    m.rowData = []
    m.fetchQueue = []
    m.activeTask = invalid
    m.activeJob = invalid
    m.loggedIn = false
    reload()
end sub

sub takeFocus()
    if m.rows.content <> invalid and m.rows.content.getChildCount() > 0 then
        m.rows.setFocus(true)
    else
        m.searchBtn.setFocus(true)
    end if
end sub

sub reload()
    m.rowData = []
    m.rows.content = CreateObject("roSGNode", "ContentNode")
    m.fetchQueue = []
    if m.activeTask <> invalid then
        m.activeTask.control = "stop"
        m.activeTask = invalid
        m.activeJob = invalid
    end if
    m.loggedIn = Store_GetAuthKey() <> ""
    updateAccountBtn()
    if m.loggedIn then
        body = FormatJson({ authKey: Store_GetAuthKey(), update: true, addFromURL: [] })
        m.fetchQueue.Push({ kind: "account", taskType: "api", method: "POST", url: Api_MethodUrl("addonCollectionGet"), body: body })
    else
        m.addons = Store_GetAddons()
        queueAddonFetches()
    end if
    startNextFetch()
    updateStatus()
end sub

sub updateAccountBtn()
    if m.loggedIn then
        m.accountBtn.text = "Account"
    else
        m.accountBtn.text = "Sign in"
    end if
end sub

sub queueAddonFetches()
    for i = 0 to m.addons.Count() - 1
        addon = m.addons[i]
        if type(addon) = "roAssociativeArray" then
            if addon.manifest = invalid then
                m.fetchQueue.Push({ kind: "manifest", addonIndex: i, url: Text_OrEmpty(addon.manifestUrl) })
            else
                queueCatalogs(i)
            end if
        end if
    end for
end sub

sub queueCatalogs(addonIndex as integer)
    addon = m.addons[addonIndex]
    catalogs = Addon_Catalogs(addon)
    for c = 0 to catalogs.Count() - 1
        cat = catalogs[c]
        if not Catalog_IsSearchOnly(cat) then
            url = addon.baseUrl + "/catalog/" + Text_OrEmpty(cat.type) + "/" + Text_OrEmpty(cat.id) + ".json"
            m.fetchQueue.Push({ kind: "catalog", addonIndex: addonIndex, catalog: cat, url: url })
        end if
    end for
end sub

sub startNextFetch()
    if m.activeTask <> invalid then return
    if m.fetchQueue.Count() = 0 then
        updateStatus()
        return
    end if
    job = m.fetchQueue.Shift()
    m.activeJob = job
    if job.taskType = "api" then
        task = CreateObject("roSGNode", "ApiTask")
        task.method = job.method
        task.body = job.body
    else
        task = CreateObject("roSGNode", "HttpTask")
    end if
    task.url = job.url
    task.observeField("done", "onFetchDone")
    m.activeTask = task
    task.control = "run"
    updateStatus()
end sub

sub onFetchDone()
    task = m.activeTask
    job = m.activeJob
    m.activeTask = invalid
    m.activeJob = invalid
    if task <> invalid and job <> invalid then
        if job.kind = "manifest" then
            handleManifest(job, task)
        else if job.kind = "catalog" then
            handleCatalog(job, task)
        else if job.kind = "account" then
            handleAccount(task)
        else if job.kind = "library" then
            handleLibrary(task)
        end if
    end if
    startNextFetch()
    updateStatus()
end sub

' The account's add-on collection. On success the account add-ons become
' the working set (and are cached), then the library fetch is queued
' ahead of the catalog fetches so its rows land first. On any failure
' the cached account add-ons (or the local list) are used instead, so
' the Home screen still works when api.strem.io is unreachable.
sub handleAccount(task as object)
    mapped = []
    parsed = invalid
    if not task.failed then parsed = ParseJson(task.response)
    result = invalid
    if parsed <> invalid and type(parsed) = "roAssociativeArray" then result = parsed.result
    addonsArr = invalid
    if result <> invalid and type(result) = "roAssociativeArray" then addonsArr = result.addons
    if addonsArr <> invalid and type(addonsArr) = "roArray" then
        seen = {}
        for each desc in addonsArr
            addon = Addon_FromDescriptor(desc)
            if addon <> invalid and not seen.DoesExist(addon.baseUrl) then
                seen[addon.baseUrl] = true
                mapped.Push(addon)
            end if
        end for
    end if
    if mapped.Count() > 0 then
        m.addons = mapped
        Store_SaveAccountAddons(mapped)
        body = FormatJson({ authKey: Store_GetAuthKey(), collection: "libraryItem", ids: [], all: true })
        m.fetchQueue.Push({ kind: "library", taskType: "api", method: "POST", url: Api_MethodUrl("datastoreGet"), body: body })
    else
        cached = Store_GetAccountAddons()
        if cached.Count() > 0 then
            m.addons = cached
        else
            m.addons = Store_GetAddons()
        end if
    end if
    queueAddonFetches()
end sub

' The account library: Continue Watching (stremio-core's rule) and the
' Library itself, newest first, ahead of every catalog row.
sub handleLibrary(task as object)
    if task.failed then return
    parsed = ParseJson(task.response)
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return
    if parsed.result = invalid or type(parsed.result) <> "roArray" then return
    ' Keep only well-formed entries, and cap the list BEFORE the O(n^2)
    ' sort in Library_SortByMtimeDesc: the datastore returns the whole
    ' library, and sorting thousands of entries on the render thread
    ' wedged the UI on the first hardware run. The rows below only ever
    ' show the newest 30 / 100 entries, so 400 is generous headroom.
    cleaned = []
    for each rawItem in parsed.result
        if type(rawItem) = "roAssociativeArray" then
            cleaned.Push(rawItem)
            if cleaned.Count() >= 400 then exit for
        end if
    end for
    items = Library_SortByMtimeDesc(cleaned)
    cw = []
    lib = []
    for each item in items
        entry = {
            id: Text_OrEmpty(item._id)
            type: Text_OrEmpty(item.type)
            name: Text_OrEmpty(item.name)
            poster: Text_OrEmpty(item.poster)
        }
        if entry.id <> "" then
            if cw.Count() < 30 and Library_IsContinueWatching(item) then cw.Push(entry)
            if lib.Count() < 100 and Library_IsInLibrary(item) then lib.Push(entry)
        end if
    end for
    if cw.Count() > 0 then addMetaRow("Continue Watching", cw)
    if lib.Count() > 0 then addMetaRow("My Library", lib)
end sub

sub handleManifest(job as object, task as object)
    if task.failed then return
    parsed = ParseJson(task.response)
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return
    if parsed.id = invalid or parsed.name = invalid then return
    if job.addonIndex < 0 or job.addonIndex >= m.addons.Count() then return
    addon = m.addons[job.addonIndex]
    if type(addon) <> "roAssociativeArray" then return
    addon.manifest = parsed
    addon.name = parsed.name
    m.addons[job.addonIndex] = addon
    if m.loggedIn then
        Store_SaveAccountAddons(m.addons)
    else
        Store_SaveAddons(m.addons)
    end if
    queueCatalogs(job.addonIndex)
end sub

sub handleCatalog(job as object, task as object)
    if task.failed then return
    parsed = ParseJson(task.response)
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return
    if parsed.metas = invalid or type(parsed.metas) <> "roArray" then return
    if parsed.metas.Count() = 0 then return
    if job.addonIndex < 0 or job.addonIndex >= m.addons.Count() then return
    addon = m.addons[job.addonIndex]
    if type(addon) <> "roAssociativeArray" then return
    cat = job.catalog
    catName = ""
    if cat <> invalid and type(cat) = "roAssociativeArray" then
        catName = Text_OrEmpty(cat.name)
        if catName = "" then catName = Text_OrEmpty(cat.id)
    end if
    entries = []
    for each meta in parsed.metas
        if type(meta) = "roAssociativeArray" then
            entries.Push({
                id: Text_OrEmpty(meta.id)
                type: Text_OrEmpty(meta.type)
                name: Text_OrEmpty(meta.name)
                poster: Text_OrEmpty(meta.poster)
            })
        end if
    end for
    addMetaRow(Text_OrEmpty(addon.name) + " - " + catName, entries)
end sub

' Append one poster row; entries are { id, type, name, poster } and the
' parallel m.rowData entry keeps the { id, type } refs for selection.
sub addMetaRow(rowTitle as string, entries as object)
    if entries.Count() = 0 then return
    rowNode = m.rows.content.CreateChild("ContentNode")
    rowNode.Title = rowTitle
    items = []
    for each entry in entries
        item = rowNode.CreateChild("ContentNode")
        item.Title = Text_OrEmpty(entry.name)
        poster = Text_OrEmpty(entry.poster)
        item.HDPosterUrl = poster
        item.SDPosterUrl = poster
        items.Push({ id: Text_OrEmpty(entry.id), type: Text_OrEmpty(entry.type) })
    end for
    m.rowData.Push(items)
end sub

sub updateStatus()
    rowCount = 0
    if m.rows.content <> invalid then rowCount = m.rows.content.getChildCount()
    if m.activeTask <> invalid or m.fetchQueue.Count() > 0 then
        if m.loggedIn then
            m.status.text = "Loading your account..."
        else
            m.status.text = "Loading catalogs..."
        end if
    else if rowCount = 0 then
        m.status.text = "No catalogs loaded. Open Add-ons to check your add-ons."
    else if m.loggedIn then
        email = Store_UserEmail()
        if email <> "" then
            m.status.text = "Signed in as " + email
        else
            m.status.text = "Signed in to your Stremio account"
        end if
    else
        m.status.text = ""
    end if
end sub

sub onItemSelected()
    idx = m.rows.rowItemSelected
    if idx = invalid or idx.Count() < 2 then return
    row = idx[0]
    col = idx[1]
    if row < 0 or row >= m.rowData.Count() then return
    items = m.rowData[row]
    if col < 0 or col >= items.Count() then return
    m.top.selectedMeta = items[col]
end sub

sub onSearchBtn()
    m.top.openSearch = true
end sub

sub onAccountBtn()
    m.top.openAccount = true
end sub

sub onAddonsBtn()
    m.top.openAddons = true
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    fc = m.top.focusedChild
    if fc = invalid then return false
    if fc.id = "rows" then
        if key = "up" then
            focused = m.rows.rowItemFocused
            if focused <> invalid and focused.Count() > 0 and focused[0] = 0 then
                m.searchBtn.setFocus(true)
                return true
            end if
        end if
    else if fc.id = "searchBtn" then
        if key = "right" then
            m.accountBtn.setFocus(true)
            return true
        else if key = "down" then
            if m.rows.content <> invalid and m.rows.content.getChildCount() > 0 then
                m.rows.setFocus(true)
                return true
            end if
        end if
    else if fc.id = "accountBtn" then
        if key = "left" then
            m.searchBtn.setFocus(true)
            return true
        else if key = "right" then
            m.addonsBtn.setFocus(true)
            return true
        else if key = "down" then
            if m.rows.content <> invalid and m.rows.content.getChildCount() > 0 then
                m.rows.setFocus(true)
                return true
            end if
        end if
    else if fc.id = "addonsBtn" then
        if key = "left" then
            m.accountBtn.setFocus(true)
            return true
        else if key = "down" then
            if m.rows.content <> invalid and m.rows.content.getChildCount() > 0 then
                m.rows.setFocus(true)
                return true
            end if
        end if
    end if
    return false
end function
