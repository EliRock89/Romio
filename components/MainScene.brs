' MainScene - owns the screen stack. Screens are shown/hidden (never
' destroyed), data is passed through fields, and each screen raises
' goBack to pop back to the previous screen.
sub init()
    m.home = m.top.findNode("home")
    m.details = m.top.findNode("details")
    m.streams = m.top.findNode("streams")
    m.player = m.top.findNode("player")
    m.search = m.top.findNode("search")
    m.addons = m.top.findNode("addons")
    m.login = m.top.findNode("login")
    m.screens = {
        home: m.home
        details: m.details
        streams: m.streams
        player: m.player
        search: m.search
        addons: m.addons
        login: m.login
    }
    m.stack = ["home"]

    m.home.observeField("selectedMeta", "onHomeMeta")
    m.home.observeField("openSearch", "onOpenSearch")
    m.home.observeField("openAddons", "onOpenAddons")
    m.home.observeField("openAccount", "onOpenAccount")
    m.login.observeField("goBack", "onLoginBack")
    m.details.observeField("streamsRequested", "onStreamsRequested")
    m.details.observeField("goBack", "onDetailsBack")
    m.streams.observeField("playStream", "onPlayStream")
    m.streams.observeField("goBack", "onStreamsBack")
    m.player.observeField("goBack", "onPlayerBack")
    m.search.observeField("selectedMeta", "onSearchMeta")
    m.search.observeField("goBack", "onSearchBack")
    m.addons.observeField("goBack", "onAddonsBack")

    m.home.callFunc("takeFocus")
end sub

sub navigate(name as string)
    currentName = m.stack[m.stack.Count() - 1]
    if currentName = name then return
    m.screens[currentName].visible = false
    m.stack.Push(name)
    m.screens[name].visible = true
    m.screens[name].callFunc("takeFocus")
end sub

sub popScreen()
    if m.stack.Count() <= 1 then return
    currentName = m.stack.Pop()
    m.screens[currentName].visible = false
    newTop = m.stack[m.stack.Count() - 1]
    m.screens[newTop].visible = true
    m.screens[newTop].callFunc("takeFocus")
    if currentName = "addons" and m.addons.addonsChanged then
        m.addons.addonsChanged = false
        m.home.refreshTick = m.home.refreshTick + 1
    end if
end sub

sub onHomeMeta()
    ref = m.home.selectedMeta
    if ref = invalid then return
    m.details.metaRef = ref
    navigate("details")
end sub

sub onOpenSearch()
    m.home.openSearch = false
    navigate("search")
end sub

sub onOpenAddons()
    m.home.openAddons = false
    navigate("addons")
end sub

sub onOpenAccount()
    m.home.openAccount = false
    navigate("login")
end sub

sub onLoginBack()
    m.login.goBack = false
    changed = m.login.authChanged
    if changed then m.login.authChanged = false
    popScreen()
    if changed then m.home.refreshTick = m.home.refreshTick + 1
end sub

sub onStreamsRequested()
    ref = m.details.streamsRequested
    if ref = invalid then return
    m.streams.streamRef = ref
    navigate("streams")
end sub

sub onPlayStream()
    data = m.streams.playStream
    if data = invalid then return
    m.player.playData = data
    navigate("player")
end sub

sub onSearchMeta()
    ref = m.search.selectedMeta
    if ref = invalid then return
    m.details.metaRef = ref
    navigate("details")
end sub

sub onDetailsBack()
    m.details.goBack = false
    popScreen()
end sub

sub onStreamsBack()
    m.streams.goBack = false
    popScreen()
end sub

sub onPlayerBack()
    m.player.goBack = false
    popScreen()
end sub

sub onSearchBack()
    m.search.goBack = false
    popScreen()
end sub

sub onAddonsBack()
    m.addons.goBack = false
    popScreen()
end sub
