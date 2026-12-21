class StackBox extends Component {
    /**
     * Creates a StackBox component for containing child controls.
     * @param {Svaner} svanerInstance The Svaner instance to which the StackBox belongs
     * @param {Object} options The options for the StackBox
     * ```
     * StackBox(gui, options, () => [...])
     * 
     * options := {
     *     ; available options
     *     name: "stack-box",
     *     font: {
     *         name: "Times New Roman",
     *         options: "s12 bold"
     *     }
     * 
     *     ; GroupBox options
     *     groupbox: { 
     *         title: "This is a StackBox",
     *         options: "Section w250 r9",
     *         events: {
     *             click: (*) => ...,
     *             ...
     *         }
     *     },
     * 
     *     ; (optional) Use a CheckBox as title
     *     checkbox: {
     *         title: "StackBox with CheckBox title",
     *         options: "Checked w250"
     *         events: {
     *             click: (*) => ...,
     *             ...
     *         }
     *     }, 
     * }
     * ```
     * @param {()=>Array<Gui.Control|AddReactive>} renderCallback The callback function to render the StackBox's content
     * ```
     * StackBox(gui, options, renderCallback)
     * 
     * renderCallback := () => [
     *     gui.AddText(...),
     *     gui.AddEdit(...)
     *     ; ...
     * ]
     * ```
     */
    __New(svanerInstance, options, renderCallback) {
        this.svaner := svanerInstance
        this.name := options.HasOwnProp("name") ? options.name : ""
        if (this.name) {
            this.svaner.components[this.name] := this
        }

        this.fontName := options.HasOwnProp("font") && options.font.HasOwnProp("name") ? options.font.name : ""
        this.fontOptions := options.HasOwnProp("font") && options.font.HasOwnProp("options") ? options.font.options : ""

        this.renderCallback := (*) => renderCallback()
        this.ctrls := []
        this.childComponents := []

        ; GroupBox option
        this.gbOptions := this.svaner.__parseOptions(options.groupbox.options)
        this.gbTitle := options.groupbox.HasOwnProp("title") && !options.HasOwnProp("checkbox") ? options.groupbox.title : ""

        ; CheckBox option
        this.checkbox := options.HasOwnProp("checkbox") ? options.checkbox : ""
        if (this.checkbox) {
            this.cbOptions := { parsed: " xs10 yp ", callbacks: [], attributes: {} }

            if (this.checkbox.HasOwnProp("options")) {
                this.cbOptions := this.svaner.__parseOptions(this.checkbox.options)
            }

            this.cbEvents := options.checkbox.HasOwnProp("events") ? options.checkbox.events : ""
        }

        ; mount controls
        this._renderStackBox(this.svaner)
        this.render := (*) => []
    }

    _saveCtrls(savedCtrls, renderedCtrls) {
        for control in renderedCtrls {
            ; native control
            if (control is Gui.Control) {
                savedCtrls.Push(control)
            }

            ; svaner control
            if (control is Svaner.Control) {
                savedCtrls.Push(control.ctrl)
            }

            ; Array
            if (control is Array) {
                this._saveCtrls(savedCtrls, control)
            }

            ; IndexList
            if (control is IndexList) {
                for listControl in control.ctrlGroups {
                    this._saveCtrls(savedCtrls, listControl)
                }
            }

            ; nested component
            if (control is Component) {
                this.ctrls.Push(control.ctrls*)
                if (control.childComponents.Length > 0) {
                    this._saveCtrls(savedCtrls, control.childComponents)
                }
            }

            ; Dynamic
            if (control is Dynamic) {
                this._saveCtrls(savedCtrls, MapExt.values(control.instanceMap))
            }
        }
    }

    _addEvents(cb) {
        if (this.checkbox && this.cbEvents) {
            for eventName, callback in this.cbEvents.OwnProps() {
                cb.OnEvent(eventName, callback)
            }
        }
    }

    setEnable(isEnabled) {
        for control in this.ctrls {
            if (A_Index < 3) {
                continue
            }

            if (
                control.HasOwnProp("attributes")
                && control.attributes.HasOwnProp("ignoreComponentBehavior")
            ) {
                continue
            }

            control.Enabled := isEnabled
        }

        if (this.HasOwnProp("cbCtrl")) {
            this.cbCtrl.Value := isEnabled
        }
    }

    _setChildComponentEnable(state, childComponents) {
        if (!childComponents.Length) {
            return
        }

        for component in childComponents {
            component.setEnable(state)
            if (component.childComponents.Length > 0) {
                this._handleChildComponentVisible(state, component.childComponents)
            }
        }
    }

    _renderStackBox(App) {
        ; mount GroupBox
        this.gbCtrl := App.AddGroupBox(this.gbOptions.parsed, this.gbTitle)
        this.gbCtrl.SetFont(this.fontOptions, this.fontName)
        this.ctrls.Push(this.gbCtrl)
        this.gbCtrl.GetPos(&gbX, &gbY, &gbWidth, &gbHeight)
        this.svaner.__applyCallbackAndAttributes(this.gbCtrl, this.gbOptions.callbacks, this.gbOptions.attributes)

        ; mount CheckBox if using check box as title
        if (this.checkbox) {
            this.cbCtrl := App.AddCheckbox(this.cbOptions.parsed, this.checkbox.title)
            this.cbCtrl.SetFont(this.fontOptions, this.fontName)
            this.cbCtrl.OnEvent("Click", (ctrl, _) => this.setEnable(ctrl.Value))
            this.ctrls.Push(this.cbCtrl)
            this.svaner.__applyCallbackAndAttributes(this.cbCtrl, this.cbOptions.callbacks, this.cbOptions.attributes)
        }

        ; add events
        if (this.HasOwnProp("cbCtrl")) {
            this._addEvents(this.cbCtrl)
        }

        ; mount controls
        this._saveCtrls(this.ctrls, this.renderCallback())

        ; set enable
        if (this.checkbox) {
            this.setEnable(this.cbCtrl.Value)
        }

        ; bottom
        bottom := App.AddText(Format("xs10 h20 w{1} y{2} h0 border", gbWidth, gbY + gbHeight))
        this.ctrls.InsertAt(this.checkbox ? 3 : 2, bottom)
    }
}