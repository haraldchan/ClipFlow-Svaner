class UnifiedAgent extends useServerAgent {
    __New(serverSettings) {
        super.__New(serverSettings)
        this.qmPool := serverSettings.HasOwnProp("qmPool") ? serverSettings.qmPool : ""
        DirCreate(this.qmPool)

        this.landowPool := serverSettings.HasOwnProp("landowPool") ? serverSettings.landowPool : ""
        DirCreate(this.landowPool)
        
        this.isAutoRestart := serverSettings.HasOwnProp("isAutoRestart") ? serverSettings.isAutoRestart : true
        this.popupTitle := "Unified Agent"

        ; toggle listening status. this needs to be async due to blocking loop when listening is on.
        effect(this.isListening, cur => SetTimer(() => this.listen(cur), -100))

        ; ongoing post(fullpath of the post json file)
        this.currentHandlingPost := ""

        ; QM2 modules
        this.qmModules := Map(
            "BlankShare", BlankShare_Action,
            "PaymentRelation", PaymentRelation_Action,
            "TransactionEntry", TransactionEntry_Action
        )

        ; delete expired posts
        this.cleanup()
        this.cleanup(this.qmPool)
        this.cleanup(this.landowPool)
    }

    /**
     * <Client | Agent>
     * @param {String} pool 
     */
    cleanup(pool := this.pool) {
        if (!DirExist(pool)) {
            return
        }

        exp := this.expiration
        loop files (pool . "\*.json") {
            if (A_LoopFileName == "online-status.json") {
                continue
            }

            if (DateDiff(A_Now, A_LoopFileTimeCreated, "Minutes") >= exp) {
                FileDelete(A_LoopFileFullPath)
            }
        }
    }


    /**
     * <Agent>
     */
    abort() {
        ; prep for restart
        this.stopBO()
        CONFIG.write(["serverAgent", "isRecovering"], true)

        ; change posts status
        this.updatePostStatus(this.currentHandlingPost, this.isAutoRestart ? "RETRY" : "ABORTED")
        this.resetPostsToPending()

        ; close all pms win
        loop {
            if (WinExist("OPERA Full Service Edition")) {
                WinKill("OPERA Full Service Edition")
            }
            Sleep(200)
        } until (!WinExist("OPERA Full Service Edition"))
    }


    /**
     * <Agent>
     */
    blockInput() {
        if (!WinExist(this.popupTitle)) {
            UnifiedAgentModal(() => this.isListening.set("离线"))
        }

        BlockInput(true)
        if (this.isListening.value == "离线") {
            BlockInput(false)
        }
    }


    /**
     * <Agent>
     */
    keepAlive() {
        if (this.isListening.value == "在线") {
            try {
                WinActivate("ahk_class SunAwtFrame")
                Send("!r")
                utils.waitLoading()
            }
        }
    }

    /**
     * <Agent>
     * @param status 
     */
    listen(status) {
        if (status == "在线") {
            this.startBO()
            loop {
                ; block input
                this.blockInput()

                ; handle post
                this.handlePosts()
                Sleep(this.interval)
            } until (this.isListening.value == "离线")
        }
        else {
            this.stopBO()
            this.startFD()
        }
    }


    /**
     * <Agent>
     */
    resetPostsToPending() {
        postsToReset := []

        postsToReset.Push(this.COLLECT("COLLECTED" A_ComputerName, this.qmPool)*)
        postsToReset.Push(this.COLLECT("RETRY", this.qmPool)*)
        postsToReset.Push(this.COLLECT("COLLECTED" A_ComputerName)*)
        postsToReset.Push(this.COLLECT("RETRY")*)

        for post in postsToReset {
            this.updatePostStatus(post.path, "PENDING")
        }
    }


    /**
     * <Agent>
     */
    recoverPMS() {
        BROWSER := FileExist("F:\360\360se6\Application\360se.exe")
            ? "F:\360\360se6\Application\360se.exe"
            : A_AppData . "\360se6\Application\360se.exe"
        PMS_URL := CONFIG.read(["serverAgent", "pmsURL"])
        PMS_USERNAME := CONFIG.read(["serverAgent", "pmsUsername"])
        PMS_PASSWORD := CONFIG.read(["serverAgent", "pmsPassword"])

        Run(BROWSER " " PMS_URL)
        WinWait("OPERA Login")
        WinMaximize("OPERA Login")
        WinActivate("OPERA Login")
        Sleep(200)

        ; log into opera
        found := PmsImageFinder.find("opera-login-anchor.png", 10)
        if (!found) {
            return found
        }
        Click(found.outX + 29, found.outY - 168)
        Sleep(100)
        Send("{TEXT}" PMS_USERNAME)
        Sleep(100)
        Send("{Tab}")
        Sleep(100)
        Send("{TEXT}" PMS_PASSWORD)
        Sleep(100)
        loop 3 {
            Send("{Tab}")
            Sleep(100)
        }
        Send("{Enter}")
        utils.waitLoading(1000)

        found := PmsImageFinder.find("pms-login.png", 5)
        if (!found) {
            return
        }
        Sleep(200)
        Click(found.outX, found.outY)

        ; wait for PMS app
        WinWait("OPERA PMS")
        WinActivate("OPERA PMS")
        Sleep(2000)
        Send("!f")
        Sleep(100)
        Send("{Down}")
        Sleep(100)
        Send("{Enter}")
        utils.waitLoading()
        WinMaximize("ahk_class SunAwtFrame")
        Sleep(100)

        return true
    }


    /**
     * <Agent>
     */
    handlePosts() {
        if (!WinExist("ahk_class SunAwtFrame")) {
            MsgBox("后台 Opera PMS 不在线。", POPUP_TITLE, "4096 T1")
            this.isListening.set("离线")
            return
        }

        this.keepAlive()

        qmPosts := this.COLLECT("PENDING", this.qmPool)
        pmnPosts := this.COLLECT("PENDING", this.pool)
        retryPosts := this.COLLECT("RETRY", this.pool)

        if (pmnPosts.Length || qmPosts.Length || retryPosts.Length) {
            WinHide(this.popupTitle)
        }

        if (qmPosts.Length) {
            this.handlePostMacroExecute(qmPosts)
        }

        if (pmnPosts.Length) {
            this.handlePostMacroExecute(pmnPosts)
        }

        if (retryPosts.Length) {
            this.handlePostMacroExecute(retryPosts)
        }

        WinShow(this.popupTitle)
        this.isListening.set("在线")
    }


    /**
     * <Agent>
     * @param {Array<CollectedPost>} posts 
     */
    handlePostMacroExecute(posts) {
        /**
         * @type {Array<CollectedPost>} 
         */
        sortedPosts := posts.sort((a, b) => b.timeCreated - a.timeCreated)

        for post in sortedPosts {
            this.currentHandlingPost := post.path

            try {
                read := FileRead(post.path, "utf-8")
            }
            catch {
                throw Error("read failed:`n`npath not found: " post.path)
            }
            if (!read) {
                this.updatePostStatus(post.path, "ABORTED")
                continue
            }

            unboxedPost := JSON.parse(read)
            if (unboxedPost is Error) {
                this.updatePostStatus(post.path, "ABORTED")
                continue
            }

            content := unboxedPost["content"]

            switch content["postType"] {
                case "pmn":
                    res := PMN_Waterfall.cascade(content["profiles"], content["overwrite"], content.has("limitDate") ? content["limitDate"] : "")
                    if (res is Error) {
                        switch res.Message {
                            case "Ended Unexpectedly":
                                this.updatePostStatus(post.path, "RETRY")
                            case "Room not found":
                                this.updatePostStatus(post.path, "NOTFOUND")
                        }
                        continue
                    }

                case "qm":
                    res := ObjBindMethod(this.qmModules[content["module"]], "USE", content["form"]).Call()
                    if (res is Error) {
                        this.updatePostStatus(post.path, "NOTFOUND")
                        continue
                    }
                    else if (res == "skip") {
                        this.updatePostStatus(post.path, "PENDING")
                        continue
                    }

                    ; create pmn post if profiles exists
                    if (content["profiles"].Capacity > 0) {
                        delegateContent := {
                            postType: "pmn",
                            overwrite: content["additionals"]["overwrite"],
                            limitDate: content["additionals"].has("limitDate") ? content["additionals"]["limitDate"] : "",
                            profiles: content["profiles"],
                        }

                        this.safePost := false
                        message := this.delegate(delegateContent)
                        this.safePost := true

                        postCreatedPath := Format(
                            "{}\status={}&bo={}&sender={}&id={}.json", 
                            this.pool, 
                            "PENDING", 
                            A_ComputerName, 
                            A_ComputerName, 
                            message.id
                        )
                        loop {
                            if (FileExist(postCreatedPath)) {
                                break
                            }
                            Sleep(500)
                        } until (A_Index > 10)
                        
                        if (!FileExist(postCreatedPath)) {
                            this.updatePostStatus(post.path, "MODIFIED")
                            return ; todo: need handling if pmn delegation fails, sending message to client
                        }

                        ; rename post file so that it can be picked up by original sender
                        FileMove(postCreatedPath, postCreatedPath.replace(A_ComputerName, unboxedPost["sender"]), true)
                    }

                case "landow":
                    res := Landow.createOrder(content["roomNum"], content["orderType"], content["qty"], content["remarks"])
                    if (res is Error) {
                        Landow.close()
                        this.updatePostStatus(post.path, "ABORTED")
                        continue
                    }
            }

            try this.updatePostStatus(post.path, "MODIFIED")
        }

        this.currentHandlingPost := ""
    }


    /**
     * <Client> Send post to pool
     * @param content post content to send
     */
    delegate(content) {
        defaultProps := match(content.postType, Map(
            "qm", () => { ; QM post
                postType: "qm",
                module: content.module, ; QM2 module name
                form: content.form,     ; form data from module component
                profiles: Map(),        ; profiles from QM2 Panel
                additionals: {}         ; additionals
            },
            "pmn", () =>  { ; PMN post
                postType: "pmn",
                mode: "waterfall",      ; single/waterfall/group
                overwrite: false,       ; isOverwrite value
                limitDate: "",          ; limit search date
                profiles: Map(),        ; json object in single, array in waterfall/group
                additionals: {}         ; additionals
            },
            "landow", () =>  {
                postType: "landow",
                roomNum: "",
                orderType: "",
                qty: 1,
                remarks: "",
            }
        ))

        c := useProps(content, defaultProps)

        postPool := match(content.postType, Map(
            "pmn", this.pool,
            "qm", this.qmPool,
            "landow", this.landowPool
        ))

        return this.POST(c.toObject(), postPool)
    }
}
