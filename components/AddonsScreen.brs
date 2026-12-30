' AddonsScreen - list installed add-ons, remove one, or add a new one by
' manifest URL. The URL is fetched and validated (must parse as JSON with
' an id and a name) before it is saved to the registry.
sub init()
    m.list = m.top.findNode("addonList")
    m.optionsGroup = m.top.findNode("optionsGroup")
    m.optionsTitle = m.top.findNode("optionsTitle")
    m.optionsList = m.top.findNode("optionsList")
    m.addGroup = m.top.findNode("addGroup")
    m.addKb = m.top.findNode("addKb")
    m.confirmAddBtn = m.top.findNode("confirmAddBtn")
    m.addStatus = m.top.findNode("addStatus")
    m.list.observeField("itemSelected", "onAddonSelected")
    m.optionsList.observeField("itemSelected", "onOptionSelected")
    m.confirmAddBtn.observeField("buttonSelected", "onConfirmAdd")
    m.hint = m.top.findNode("hint")
    m.defaultHint = m.hint.text
    m.addons = []
    m.selectedAddon = -1
    m.addTask = invalid
    rebuildList()
end sub

sub takeFocus()
    m.list.setFocus(true)
end sub

sub rebuildList()
    if Store_GetAuthKey() <> "" then
        m.hint.text = "You are signed in: Home uses your Stremio account's add-ons. This list is kept for when you sign out."
    else
        m.hint.text = m.defaultHint
    end if
    m.addons = Store_GetAddons()
    root = CreateObject("roSGNode", "ContentNode")
    for each addon in m.addons
        item = root.CreateChild("ContentNode")
        item.Title = Text_OrEmpty(addon.name)
    end for
    addItem = root.CreateChild("ContentNode")
    addItem.Title = "+ Add add-on..."
    m.list.content = root
end sub

sub onAddonSelected()
    idx = m.list.itemSelected
    if idx < 0 then return
    if idx >= m.addons.Count() then
        ' the "+ Add add-on..." row
        m.addStatus.text = ""
        m.addGroup.visible = true
        m.addKb.setFocus(true)
        return
    end if
    m.selectedAddon = idx
    m.optionsTitle.text = Text_OrEmpty(m.addons[idx].name)
    root = CreateObject("roSGNode", "ContentNode")
    removeItem = root.CreateChild("ContentNode")
    removeItem.Title = "Remove this add-on"
    cancelItem = root.CreateChild("ContentNode")
    cancelItem.Title = "Cancel"
    m.optionsList.content = root
    m.optionsGroup.visible = true
    m.optionsList.setFocus(true)
end sub

sub onOptionSelected()
    idx = m.optionsList.itemSelected
    m.optionsGroup.visible = false
    if idx = 0 and m.selectedAddon >= 0 and m.selectedAddon < m.addons.Count() then
        m.addons.Delete(m.selectedAddon)
        if m.addons.Count() = 0 then m.addons = Store_DefaultAddons()
        Store_SaveAddons(m.addons)
        m.top.addonsChanged = true
        rebuildList()
    end if
    m.selectedAddon = -1
    m.list.setFocus(true)
end sub

sub onConfirmAdd()
    url = ""
    textBox = m.addKb.textEditBox
    if textBox <> invalid then url = Text_Trim(textBox.text)
    if url = "" then
        m.addStatus.text = "Enter a manifest URL first."
        return
    end if
    if m.addTask <> invalid then return
    m.pendingUrl = url
    m.addStatus.text = "Fetching " + url + " ..."
    task = CreateObject("roSGNode", "HttpTask")
    task.url = url
    task.observeField("done", "onManifestFetched")
    m.addTask = task
    task.control = "run"
end sub

sub onManifestFetched()
    task = m.addTask
    m.addTask = invalid
    if task = invalid then return
    if task.failed then
        m.addStatus.text = "Could not fetch that URL (HTTP " + Text_Trim(Str(task.httpCode)) + "). Check the address and try again."
        return
    end if
    parsed = ParseJson(task.response)
    if parsed = invalid or parsed.id = invalid or parsed.name = invalid then
        m.addStatus.text = "That URL did not return a valid add-on manifest."
        return
    end if
    url = m.pendingUrl
    for each existing in m.addons
        if existing.manifestUrl = url then
            m.addStatus.text = parsed.name + " is already installed."
            return
        end if
    end for
    m.addons.Push({
        name: parsed.name
        manifestUrl: url
        baseUrl: Addon_BaseFromManifestUrl(url)
        manifest: parsed
    })
    Store_SaveAddons(m.addons)
    m.top.addonsChanged = true
    rebuildList()
    m.addStatus.text = "Added " + parsed.name + ". Press Back to return to the add-on list."
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" then
        if m.addGroup.visible then
            m.addGroup.visible = false
            m.list.setFocus(true)
            return true
        else if m.optionsGroup.visible then
            m.optionsGroup.visible = false
            m.list.setFocus(true)
            return true
        end if
        m.top.goBack = true
        return true
    end if
    if m.addGroup.visible then
        fc = m.top.focusedChild
        if fc <> invalid then
            ' focusedChild is addGroup (a Group); check which leaf has focus
            ' by walking: the group's focusedChild chain.
            leaf = fc
            while leaf.focusedChild <> invalid
                leaf = leaf.focusedChild
            end while
            if leaf.id = "addKb" and key = "down" then
                m.confirmAddBtn.setFocus(true)
                return true
            else if leaf.id = "confirmAddBtn" and key = "up" then
                m.addKb.setFocus(true)
                return true
            end if
        end if
    end if
    return false
end function
