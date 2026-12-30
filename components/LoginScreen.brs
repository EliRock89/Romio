' LoginScreen - sign in to a Stremio account. Three real mechanisms, all
' documented in docs/stremio-account-research.md:
'   1. Stremio Link (the official TV flow): create a code at
'      link.stremio.com, show its QR + the 4-character code, poll the
'      read endpoint until the user signs in on their phone, then store
'      the returned authKey. No password ever touches the TV.
'   2. Email + password against POST api.strem.io/api/login.
'   3. Paste an existing authKey, validated with api/getUser.
' Only the authKey (and the public user object) is ever stored, in the
' registry - never a password.
sub init()
    m.linkGroup = m.top.findNode("linkGroup")
    m.accountGroup = m.top.findNode("accountGroup")
    m.accountStatus = m.top.findNode("accountStatus")
    m.qrPoster = m.top.findNode("qrPoster")
    m.codeLabel = m.top.findNode("codeLabel")
    m.linkStatus = m.top.findNode("linkStatus")
    m.newCodeBtn = m.top.findNode("newCodeBtn")
    m.emailBtn = m.top.findNode("emailBtn")
    m.authKeyBtn = m.top.findNode("authKeyBtn")
    m.formError = m.top.findNode("formError")
    m.signedInLabel = m.top.findNode("signedInLabel")
    m.logoutBtn = m.top.findNode("logoutBtn")
    m.formGroup = m.top.findNode("formGroup")
    m.formTitle = m.top.findNode("formTitle")
    m.formPrompt = m.top.findNode("formPrompt")
    m.formKb = m.top.findNode("formKb")
    m.formConfirmBtn = m.top.findNode("formConfirmBtn")
    m.formStatus = m.top.findNode("formStatus")
    m.pollTimer = m.top.findNode("pollTimer")
    m.navTimer = m.top.findNode("navTimer")

    m.newCodeBtn.observeField("buttonSelected", "onNewCode")
    m.emailBtn.observeField("buttonSelected", "onEmailBtn")
    m.authKeyBtn.observeField("buttonSelected", "onAuthKeyBtn")
    m.logoutBtn.observeField("buttonSelected", "onLogout")
    m.formConfirmBtn.observeField("buttonSelected", "onFormConfirm")
    m.pollTimer.observeField("fire", "onPollTick")
    m.navTimer.observeField("fire", "onNavTimer")
    m.qrPoster.observeField("loadStatus", "onQrLoadStatus")

    m.task = invalid
    m.taskKind = ""
    m.linkCode = ""
    m.linkUrl = ""
    m.qrFellBack = false
    m.polling = false
    m.pollCount = 0
    m.pendingKey = ""
    m.formStep = ""
    m.email = ""
end sub

sub takeFocus()
    refreshState()
    if Store_GetAuthKey() <> "" then
        m.logoutBtn.setFocus(true)
    else if m.linkCode = "" then
        startLinkCreate()
        m.newCodeBtn.setFocus(true)
    else
        startPolling()
        m.newCodeBtn.setFocus(true)
    end if
end sub

sub refreshState()
    key = Store_GetAuthKey()
    if key <> "" then
        stopPolling()
        m.linkGroup.visible = false
        m.accountGroup.visible = true
        email = Store_UserEmail()
        if email <> "" then
            m.signedInLabel.text = "Signed in as " + email + ". Your add-ons and library now come from your Stremio account."
            m.accountStatus.text = "Signed in as " + email
        else
            m.signedInLabel.text = "Signed in. Your add-ons and library now come from your Stremio account."
            m.accountStatus.text = "Signed in"
        end if
    else
        m.linkGroup.visible = true
        m.accountGroup.visible = false
        m.accountStatus.text = "Not signed in"
    end if
end sub

' --- Stremio Link flow -----------------------------------------------------

sub startLinkCreate()
    stopPolling()
    m.linkCode = ""
    m.linkUrl = ""
    m.qrFellBack = false
    m.codeLabel.text = "Code: ...."
    m.linkStatus.text = "Contacting Stremio Link..."
    startApi("linkCreate", "GET", Link_CreateUrl(), "")
end sub

sub startPolling()
    if m.linkCode = "" then return
    m.polling = true
    m.pollTimer.control = "start"
end sub

sub stopPolling()
    m.polling = false
    m.pollTimer.control = "stop"
end sub

sub onPollTick()
    if not m.polling then return
    if m.task <> invalid then return
    startApi("linkRead", "GET", Link_ReadUrl(m.linkCode), "")
end sub

sub onNewCode()
    m.formError.text = ""
    startLinkCreate()
end sub

sub handleLinkCreate(task as object)
    parsed = invalid
    if not task.failed then parsed = ParseJson(task.response)
    result = invalid
    if parsed <> invalid and type(parsed) = "roAssociativeArray" then result = parsed.result
    if result = invalid or type(result) <> "roAssociativeArray" or result.code = invalid then
        m.linkStatus.text = "Stremio Link did not answer. Check the connection, then choose 'Get a new code'."
        return
    end if
    m.linkCode = Text_OrEmpty(result.code)
    m.codeLabel.text = "Code: " + m.linkCode
    qr = Text_OrEmpty(result.qrcode)
    link = Text_OrEmpty(result.link)
    m.linkUrl = link
    m.qrFellBack = false
    if Left(qr, 4) = "http" then
        m.qrPoster.uri = qr
    else if link <> "" then
        ' The service's qrcode value was not a loadable image URL, so
        ' render the QR for the link ourselves via a QR image service.
        m.qrPoster.uri = "https://api.qrserver.com/v1/create-qr-code/?size=280x280&margin=8&data=" + Url_Escape(link)
    end if
    m.linkStatus.text = "Waiting for you to sign in on your phone..."
    m.pollCount = 0
    startPolling()
end sub

' Stremio's own QR image is primary; if the Poster reports it failed to
' load, fall back once to rendering the link URL via a QR image service.
sub onQrLoadStatus()
    if m.qrPoster.loadStatus <> "failed" then return
    if m.qrFellBack then return
    if m.linkUrl = "" then return
    m.qrFellBack = true
    m.qrPoster.uri = "https://api.qrserver.com/v1/create-qr-code/?size=280x280&margin=8&data=" + Url_Escape(m.linkUrl)
end sub

sub handleLinkRead(task as object)
    m.pollCount = m.pollCount + 1
    parsed = invalid
    if task.response <> invalid and task.response <> "" then parsed = ParseJson(task.response)
    result = invalid
    if parsed <> invalid and type(parsed) = "roAssociativeArray" then result = parsed.result
    if result <> invalid and type(result) = "roAssociativeArray" then
        authKey = Text_OrEmpty(result.authKey)
        if authKey <> "" then
            stopPolling()
            m.pendingKey = authKey
            m.linkStatus.text = "Signed in on your phone - finishing here..."
            startApi("getUser", "POST", Api_MethodUrl("getUser"), FormatJson({ authKey: authKey }))
            return
        end if
    end if
    if task.httpCode = 404 or task.httpCode = 410 then
        expireLink()
        return
    end if
    code = Api_ErrorCode(parsed)
    if code = 404 or code = 410 then
        expireLink()
        return
    end if
    if m.pollCount > 100 then
        ' ~5 minutes at one poll per 3 seconds: the code's lifetime.
        expireLink()
        return
    end if
    ' error 101 (still waiting), other API errors, and transient network
    ' failures all mean the same thing here: keep polling.
end sub

sub expireLink()
    stopPolling()
    m.linkCode = ""
    m.codeLabel.text = "Code: expired"
    m.linkStatus.text = "That code expired. Choose 'Get a new code' to try again."
    m.newCodeBtn.setFocus(true)
end sub

' --- Email / auth-key form -------------------------------------------------

sub openForm(stepName as string, title as string, prompt as string, confirmText as string)
    m.formStep = stepName
    m.formTitle.text = title
    m.formPrompt.text = prompt
    m.formConfirmBtn.text = confirmText
    m.formStatus.text = ""
    m.formKb.textEditBox.text = ""
    m.formGroup.visible = true
    m.formKb.setFocus(true)
end sub

sub closeForm()
    m.formGroup.visible = false
    m.formStep = ""
    if m.formReturnTo = "authkey" then
        m.authKeyBtn.setFocus(true)
    else
        m.emailBtn.setFocus(true)
    end if
end sub

sub onEmailBtn()
    m.formReturnTo = "email"
    openForm("email", "Sign in with email", "Type your Stremio account email, then choose Next.", "Next")
end sub

sub onAuthKeyBtn()
    m.formReturnTo = "authkey"
    openForm("authkey", "Paste an auth key", "Paste your Stremio auth key (from a signed-in Stremio app), then choose Save. It is checked with Stremio before anything is stored.", "Save")
end sub

sub onFormConfirm()
    text = ""
    if m.formKb.textEditBox <> invalid then text = Text_Trim(m.formKb.textEditBox.text)
    if m.formStep = "email" then
        if text = "" or Instr(1, text, "@") = 0 then
            m.formStatus.text = "That does not look like an email address yet."
            return
        end if
        m.email = text
        openForm("password", "Sign in with email", "Type the password for " + m.email + ", then choose Sign in. The password is sent to Stremio over HTTPS and is never stored on this Roku.", "Sign in")
    else if m.formStep = "password" then
        if text = "" then
            m.formStatus.text = "Type your password first."
            return
        end if
        body = FormatJson({ email: m.email, password: text })
        closeForm()
        m.formError.text = "Signing in..."
        startApi("login", "POST", Api_MethodUrl("login"), body)
    else if m.formStep = "authkey" then
        if text = "" then
            m.formStatus.text = "Paste the auth key first."
            return
        end if
        m.pendingKey = text
        closeForm()
        m.formError.text = "Checking that auth key with Stremio..."
        startApi("getUser", "POST", Api_MethodUrl("getUser"), FormatJson({ authKey: text }))
    end if
end sub

sub handleLogin(task as object)
    parsed = invalid
    if not task.failed then parsed = ParseJson(task.response)
    result = invalid
    if parsed <> invalid and type(parsed) = "roAssociativeArray" then result = parsed.result
    if result = invalid or type(result) <> "roAssociativeArray" or result.authKey = invalid then
        msg = Api_ErrorMessage(parsed)
        if msg = "" then msg = "Sign-in failed. Check the email and password and try again."
        m.formError.text = msg
        return
    end if
    Store_SaveUserAndKey(result.user, Text_OrEmpty(result.authKey))
    finishAuth()
end sub

sub handleGetUser(task as object)
    parsed = invalid
    if not task.failed then parsed = ParseJson(task.response)
    result = invalid
    if parsed <> invalid and type(parsed) = "roAssociativeArray" then result = parsed.result
    ' A valid user object carries an _id, an email, or both; accept either.
    if result = invalid or type(result) <> "roAssociativeArray" or (result._id = invalid and result.email = invalid) then
        m.pendingKey = ""
        msg = Api_ErrorMessage(parsed)
        if msg = "" then msg = "Stremio did not accept that sign-in. Try again."
        if m.linkCode <> "" then
            m.linkStatus.text = msg
        else
            m.formError.text = msg
        end if
        return
    end if
    Store_SaveUserAndKey(result, m.pendingKey)
    m.pendingKey = ""
    finishAuth()
end sub

sub finishAuth()
    stopPolling()
    m.linkCode = ""
    m.top.authChanged = true
    ' Defer the navigation: firing goBack from inside the API-completion
    ' callback stack wedged the render thread on the first hardware run
    ' (the screen froze with a dead remote right after sign-in). A short
    ' one-shot timer lets this callback finish before MainScene pops
    ' back to Home and starts the account sync.
    m.navTimer.control = "start"
end sub

sub onNavTimer()
    m.top.goBack = true
end sub

' --- Log out ---------------------------------------------------------------

sub onLogout()
    key = Store_GetAuthKey()
    if key <> "" then
        ' Best effort: tell Stremio the session is over. Local sign-out
        ' happens either way (see handleLogout).
        startApi("logout", "POST", Api_MethodUrl("logout"), FormatJson({ authKey: key }))
    else
        Store_ClearAuth()
        afterLogout()
    end if
end sub

sub handleLogout()
    Store_ClearAuth()
    afterLogout()
end sub

sub afterLogout()
    m.top.authChanged = true
    refreshState()
    startLinkCreate()
    m.newCodeBtn.setFocus(true)
end sub

' --- Shared request plumbing ------------------------------------------------

sub startApi(kind as string, method as string, url as string, body as string)
    if m.task <> invalid then return
    task = CreateObject("roSGNode", "ApiTask")
    task.url = url
    task.method = method
    task.body = body
    task.observeField("done", "onApiDone")
    m.task = task
    m.taskKind = kind
    task.control = "run"
end sub

sub onApiDone()
    task = m.task
    kind = m.taskKind
    m.task = invalid
    m.taskKind = ""
    if task = invalid then return
    if kind = "linkCreate" then
        handleLinkCreate(task)
    else if kind = "linkRead" then
        handleLinkRead(task)
    else if kind = "login" then
        handleLogin(task)
    else if kind = "getUser" then
        handleGetUser(task)
    else if kind = "logout" then
        handleLogout()
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "back" then
        if m.formGroup.visible then
            closeForm()
            return true
        end if
        stopPolling()
        m.top.goBack = true
        return true
    end if
    if m.formGroup.visible then
        fc = m.top.focusedChild
        if fc <> invalid then
            leaf = fc
            while leaf.focusedChild <> invalid
                leaf = leaf.focusedChild
            end while
            if leaf.id = "formKb" and key = "down" then
                m.formConfirmBtn.setFocus(true)
                return true
            else if leaf.id = "formConfirmBtn" and key = "up" then
                m.formKb.setFocus(true)
                return true
            end if
        end if
        return false
    end if
    if m.accountGroup.visible then return false
    ' Link group focus chain.
    fc = m.top.focusedChild
    if fc = invalid then return false
    leaf = fc
    while leaf.focusedChild <> invalid
        leaf = leaf.focusedChild
    end while
    if leaf.id = "newCodeBtn" and key = "down" then
        m.emailBtn.setFocus(true)
        return true
    else if leaf.id = "emailBtn" then
        if key = "up" then
            m.newCodeBtn.setFocus(true)
            return true
        else if key = "right" then
            m.authKeyBtn.setFocus(true)
            return true
        end if
    else if leaf.id = "authKeyBtn" then
        if key = "up" then
            m.newCodeBtn.setFocus(true)
            return true
        else if key = "left" then
            m.emailBtn.setFocus(true)
            return true
        end if
    end if
    return false
end function
