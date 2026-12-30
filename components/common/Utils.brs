' Utils.brs - shared helpers for Irie Stream screens.
' Included into screens via an extra <script> tag in each component XML.
' Every function is prefixed (Store_ / Addon_ / Catalog_ / Url_ / Text_)
' so names never collide with a screen's own functions.
'
' Data model: an "addon" is an associative array:
'   { name: string, manifestUrl: string, baseUrl: string, manifest: AA or invalid }
' The list of addons is persisted as JSON in a registry section.

function Store_Section() as object
    return CreateObject("roRegistrySection", "IrieStream")
end function

function Store_DefaultAddons() as object
    addons = []
    addons.Push({
        name: "Cinemeta"
        manifestUrl: "https://v3-cinemeta.strem.io/manifest.json"
        baseUrl: "https://v3-cinemeta.strem.io"
        manifest: invalid
    })
    return addons
end function

function Store_GetAddons() as object
    sec = Store_Section()
    raw = sec.Read("addons")
    if raw = invalid or raw = "" then
        addons = Store_DefaultAddons()
        Store_SaveAddons(addons)
        return addons
    end if
    parsed = ParseJson(raw)
    if parsed = invalid or type(parsed) <> "roArray" then
        return Store_DefaultAddons()
    end if
    if parsed.Count() = 0 then return Store_DefaultAddons()
    return parsed
end function

sub Store_SaveAddons(addons as object)
    sec = Store_Section()
    sec.Write("addons", FormatJson(addons))
    sec.Flush()
end sub

' Derive the add-on base URL from its manifest URL by stripping a trailing
' "/manifest.json" (or, failing that, the last path segment).
function Addon_BaseFromManifestUrl(url as string) as string
    p = Instr(1, url, "/manifest.json")
    if p > 0 then return Left(url, p - 1)
    lastSlash = 0
    for i = 1 to Len(url)
        if Mid(url, i, 1) = "/" then lastSlash = i
    end for
    if lastSlash > 0 then return Left(url, lastSlash - 1)
    return url
end function

' A manifest's "resources" array mixes plain strings ("stream") and objects
' ({name: "stream", types: [...]}). Handle both shapes.
function Addon_HasResource(addon as object, resourceName as string) as boolean
    if addon = invalid or type(addon) <> "roAssociativeArray" then return false
    manifest = addon.manifest
    if manifest = invalid or type(manifest) <> "roAssociativeArray" then return false
    resources = manifest.resources
    if resources = invalid or type(resources) <> "roArray" then return false
    for each res in resources
        t = type(res)
        if t = "String" or t = "roString" then
            if res = resourceName then return true
        else if t = "roAssociativeArray" then
            if res.name <> invalid and res.name = resourceName then return true
        end if
    end for
    return false
end function

function Addon_Catalogs(addon as object) as object
    result = []
    if addon = invalid or type(addon) <> "roAssociativeArray" then return result
    if addon.manifest = invalid or type(addon.manifest) <> "roAssociativeArray" then return result
    catalogs = addon.manifest.catalogs
    if catalogs = invalid or type(catalogs) <> "roArray" then return result
    for each cat in catalogs
        if type(cat) = "roAssociativeArray" then result.Push(cat)
    end for
    return result
end function

' Catalogs whose manifest extra REQUIRES a search term must not be browsed
' on the Home screen (they would return nothing useful without a query).
function Catalog_IsSearchOnly(cat as object) as boolean
    if cat = invalid or type(cat) <> "roAssociativeArray" or cat.extra = invalid then return false
    if type(cat.extra) <> "roArray" then return false
    for each ex in cat.extra
        if type(ex) = "roAssociativeArray" and ex.name <> invalid and ex.name = "search" then
            if ex.isRequired <> invalid and ex.isRequired = true then return true
        end if
    end for
    return false
end function

function Catalog_SupportsSearch(cat as object) as boolean
    if cat = invalid or type(cat) <> "roAssociativeArray" or cat.extra = invalid then return false
    if type(cat.extra) <> "roArray" then return false
    for each ex in cat.extra
        if type(ex) = "roAssociativeArray" and ex.name <> invalid and ex.name = "search" then return true
    end for
    return false
end function

function Url_Escape(s as string) as string
    xfer = CreateObject("roUrlTransfer")
    return xfer.Escape(s)
end function

' Coerce any JSON scalar to a display string; "" for anything else.
function Text_OrEmpty(v as dynamic) as string
    if v = invalid then return ""
    t = type(v)
    if t = "String" or t = "roString" then return v
    if t = "Integer" or t = "roInt" or t = "LongInteger" or t = "roLongInteger" then return Text_Trim(Str(v))
    if t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" then return Text_Trim(Str(v))
    if t = "Boolean" or t = "roBoolean" then
        if v then return "true"
        return "false"
    end if
    return ""
end function

' Roku can only play streams that carry a direct URL. Torrent entries
' (infoHash / magnet, no url) are NOT playable on Roku.
function Streams_Playable(stream as object) as boolean
    if stream = invalid or type(stream) <> "roAssociativeArray" then return false
    if stream.url <> invalid and stream.url <> "" then return true
    return false
end function

' Trim spaces and common whitespace from both ends (plain BrightScript
' has no global Trim function, so do it by hand).
function Text_Trim(s as dynamic) as string
    if s = invalid then return ""
    str = Text_OrEmpty(s)
    n = Len(str)
    if n = 0 then return ""
    startPos = 1
    endPos = n
    while startPos <= endPos
        ch = Mid(str, startPos, 1)
        if ch = " " or ch = Chr(9) or ch = Chr(10) or ch = Chr(13) then
            startPos = startPos + 1
        else
            exit while
        end if
    end while
    while endPos >= startPos
        ch = Mid(str, endPos, 1)
        if ch = " " or ch = Chr(9) or ch = Chr(10) or ch = Chr(13) then
            endPos = endPos - 1
        else
            exit while
        end if
    end while
    if endPos < startPos then return ""
    return Mid(str, startPos, endPos - startPos + 1)
end function

' Join an array of strings with a separator (plain BrightScript has no
' reliable array Join across OS versions, so do it by hand).
function Text_Join(items as object, sep as string) as string
    out = ""
    if items = invalid then return out
    first = true
    for each it in items
        if not first then out = out + sep
        out = out + Text_OrEmpty(it)
        first = false
    end for
    return out
end function

' First line of a (possibly multi-line) string, for single-line labels.
function Text_FirstLine(s as string) as string
    p = Instr(1, s, Chr(10))
    if p > 0 then return Left(s, p - 1)
    return s
end function

' ---------------------------------------------------------------------------
' Stremio account support (v2). Protocol sources are documented in
' docs/stremio-account-research.md: the account API is JSON-RPC over POST
' at https://api.strem.io/api/<method> with the authKey in the body
' (Stremio/stremio-api-client), and the TV link flow lives at
' link.stremio.com (Stremio/stremio-account-link-ui).
' ---------------------------------------------------------------------------

function Api_MethodUrl(method as string) as string
    return "https://api.strem.io/api/" + method
end function

function Link_CreateUrl() as string
    return "https://link.stremio.com/api/v2/create?type=Create"
end function

function Link_ReadUrl(code as string) as string
    return "https://link.stremio.com/api/v2/read?type=Read&code=" + Url_Escape(code)
end function

function Store_GetAuthKey() as string
    sec = Store_Section()
    key = sec.Read("authKey")
    if key = invalid then return ""
    return key
end function

sub Store_SaveAuthKey(key as string)
    sec = Store_Section()
    sec.Write("authKey", key)
    sec.Flush()
end sub

function Store_GetUser() as object
    sec = Store_Section()
    raw = sec.Read("user")
    if raw = invalid or raw = "" then return invalid
    parsed = ParseJson(raw)
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return invalid
    return parsed
end function

sub Store_SaveUser(user as object)
    sec = Store_Section()
    if user = invalid then
        sec.Delete("user")
    else
        sec.Write("user", FormatJson(user))
    end if
    sec.Flush()
end sub

sub Store_ClearAuth()
    sec = Store_Section()
    sec.Delete("authKey")
    sec.Delete("user")
    sec.Delete("accountAddons")
    sec.Flush()
end sub

sub Store_SaveUserAndKey(user as object, key as string)
    Store_SaveAuthKey(key)
    Store_SaveUser(user)
end sub

function Store_UserEmail() as string
    user = Store_GetUser()
    if user = invalid then return ""
    return Text_OrEmpty(user.email)
end function

' The account's add-on list, cached in the registry so the Home screen
' still has something to show when api.strem.io is unreachable.
function Store_GetAccountAddons() as object
    sec = Store_Section()
    raw = sec.Read("accountAddons")
    if raw = invalid or raw = "" then return []
    parsed = ParseJson(raw)
    if parsed = invalid or type(parsed) <> "roArray" then return []
    return parsed
end function

sub Store_SaveAccountAddons(addons as object)
    sec = Store_Section()
    sec.Write("accountAddons", FormatJson(addons))
    sec.Flush()
end sub

' Map one addonCollectionGet descriptor ({ transportUrl, manifest, ... })
' to our addon shape. The configured URL an add-on carries in the account
' (e.g. Torrentio with its debrid config) is inside transportUrl, so it
' flows through untouched.
function Addon_FromDescriptor(desc as object) as object
    if desc = invalid or type(desc) <> "roAssociativeArray" then return invalid
    base = Text_Trim(Text_OrEmpty(desc.transportUrl))
    while base <> "" and Right(base, 1) = "/"
        base = Left(base, Len(base) - 1)
    end while
    if base = "" then return invalid
    manifest = desc.manifest
    if manifest <> invalid and type(manifest) <> "roAssociativeArray" then manifest = invalid
    name = ""
    if manifest <> invalid then name = Text_OrEmpty(manifest.name)
    if name = "" then name = base
    return {
        name: name
        manifestUrl: base + "/manifest.json"
        baseUrl: base
        manifest: manifest
    }
end function

' api.strem.io errors arrive as { error: { message, code } } (sometimes a
' bare string). Pull the human-readable part out.
function Api_ErrorMessage(parsed as object) as string
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return ""
    err = parsed.error
    if err = invalid then return ""
    t = type(err)
    if t = "String" or t = "roString" then return err
    if t = "roAssociativeArray" then return Text_OrEmpty(err.message)
    return ""
end function

function Api_ErrorCode(parsed as object) as integer
    if parsed = invalid or type(parsed) <> "roAssociativeArray" then return 0
    err = parsed.error
    if err = invalid or type(err) <> "roAssociativeArray" then return 0
    code = err.code
    if code = invalid then return 0
    t = type(code)
    if t = "Integer" or t = "roInt" then return code
    if t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" then return Int(code)
    return 0
end function

' Coerce a JSON number to a double; 0 for anything else.
function Num_OrZero(v as dynamic) as double
    if v = invalid then return 0
    t = type(v)
    if t = "Integer" or t = "roInt" or t = "LongInteger" or t = "roLongInteger" then return Cdbl(v)
    if t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" then return Cdbl(v)
    return 0
end function

' Continue Watching rule, from stremio-core
' src/types/library/library_item.rs (is_in_continue_watching):
' type != "other" AND (!removed OR temp) AND state.timeOffset > 0.
function Library_IsContinueWatching(item as object) as boolean
    if item = invalid or type(item) <> "roAssociativeArray" then return false
    if Text_OrEmpty(item.type) = "other" then return false
    removed = false
    if item.removed <> invalid and item.removed = true then removed = true
    temp = false
    if item.temp <> invalid and item.temp = true then temp = true
    if removed and not temp then return false
    state = item.state
    if state = invalid or type(state) <> "roAssociativeArray" then return false
    return Num_OrZero(state.timeOffset) > 0
end function

' The Library proper is everything that has not been removed.
function Library_IsInLibrary(item as object) as boolean
    if item = invalid or type(item) <> "roAssociativeArray" then return false
    if item.removed <> invalid and item.removed = true then return false
    return true
end function

' Newest first. Library _mtime values are ISO-8601 UTC strings, which
' sort chronologically as plain strings. This is an O(n^2) bubble sort
' that runs on the render thread, so callers MUST cap the input first
' (HomeScreen slices the library to a few hundred entries before
' calling); entries that are not associative arrays sort as "".
function Library_SortByMtimeDesc(items as object) as object
    if items = invalid or type(items) <> "roArray" then return []
    n = items.Count()
    if n < 2 then return items
    for i = 0 to n - 2
        for j = 0 to n - 2 - i
            a = ""
            b = ""
            if type(items[j]) = "roAssociativeArray" then a = Text_OrEmpty(items[j]._mtime)
            if type(items[j + 1]) = "roAssociativeArray" then b = Text_OrEmpty(items[j + 1]._mtime)
            if a < b then
                tmp = items[j]
                items[j] = items[j + 1]
                items[j + 1] = tmp
            end if
        end for
    end for
    return items
end function
