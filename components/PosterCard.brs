sub init()
    m.poster = m.top.findNode("poster")
    m.title = m.top.findNode("title")
    m.ring = m.top.findNode("ring")
end sub

sub showContent()
    item = m.top.itemContent
    if item = invalid then return
    poster = ""
    if item.HDPosterUrl <> invalid and item.HDPosterUrl <> "" then
        poster = item.HDPosterUrl
    else if item.SDPosterUrl <> invalid then
        poster = item.SDPosterUrl
    end if
    m.poster.uri = poster
    m.title.text = item.Title
end sub

sub showFocus()
    focused = false
    if m.top.itemHasFocus then focused = true
    if m.top.focusPercent > 0.9 then focused = true
    m.ring.visible = focused
end sub
