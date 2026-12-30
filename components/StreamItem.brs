sub init()
    m.bg = m.top.findNode("bg")
    m.line1 = m.top.findNode("line1")
    m.line2 = m.top.findNode("line2")
    m.badge = m.top.findNode("badge")
end sub

sub showContent()
    item = m.top.itemContent
    if item = invalid then return
    m.line1.text = item.line1
    m.line2.text = item.line2
    if item.playable then
        m.badge.text = ""
        m.line1.color = "0xFFFFFFFF"
        m.line2.color = "0xB9C4BCFF"
    else
        m.badge.text = "NEEDS DEBRID"
        m.line1.color = "0x9AA39BFF"
        m.line2.color = "0x767D76FF"
    end if
end sub

sub showFocus()
    if m.top.itemHasFocus or m.top.focusPercent > 0.9 then
        m.bg.color = "0x2E4634FF"
    else
        m.bg.color = "0x161C18FF"
    end if
end sub
