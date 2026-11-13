package ui.modal.dialog;

class ExportLevelPng extends ui.modal.Dialog {
	static var UI_DIR_ID = "exportLevelPng";

	var level : data.Level;
	var jConfirm : js.jquery.JQuery;

	public function new(level:data.Level) {
		super();
		this.level = level;
		loadTemplate("exportLevelPng");

		jContent.find("h2.title").text( L.t._("Export level \"::id::\" to PNG", { id:level.identifier }) );
		jContent.find(".size").text( L.t._("Image size: ::w:: x ::h:: px (same as the level)", { w:level.pxWid, h:level.pxHei }) );
		jConfirm = jContent.find("button.confirm");

		// Layers (same order as the editor layers list), defaults to current editor visibility
		var jList = jContent.find("ul.layerList");
		for(ld in project.defs.layers) {
			var li = level.getLayerInstance(ld);
			if( li==null )
				continue;

			var id = "exportPngLayer"+ld.uid;
			var jLi = new J('<li/>');
			jLi.appendTo(jList);

			var jCheck = new J('<input type="checkbox"/>');
			jCheck.attr("id", id);
			jCheck.attr("layerDefUid", Std.string(ld.uid));
			jCheck.prop("checked", editor.levelRender.isLayerVisible(li, true));
			jCheck.change( _->updateState() );
			jCheck.appendTo(jLi);

			var jLabel = new J('<label/>');
			jLabel.attr("for", id);
			jLabel.append( JsTools.createLayerTypeIcon2(ld.type) );
			jLabel.append( new J('<span class="name"/>').text(ld.identifier) );
			jLabel.appendTo(jLi);
		}
		jContent.find(".selectAll").click( _->{
			jList.find("input").prop("checked", true);
			updateState();
		});
		jContent.find(".selectNone").click( _->{
			jList.find("input").prop("checked", false);
			updateState();
		});

		// Background (remembered)
		var jBg = jContent.find("#exportPngBg");
		jBg.prop("checked", !settings.getUiStateBool(ExportLevelPngNoBg));
		jBg.change( _->{
			settings.setUiStateBool(ExportLevelPngNoBg, !jBg.prop("checked"));
			updateState();
		});

		// Grid: sizes actually used by the project layers, defaults to current layer one
		var jGrid = jContent.find("#exportPngGrid");
		var jGridSize = jContent.find("#exportPngGridSize");
		var sizes : Array<Int> = [];
		for(ld in project.defs.layers)
			if( !sizes.contains(ld.gridSize) )
				sizes.push(ld.gridSize);
		if( sizes.length==0 )
			sizes.push(project.defaultGridSize);
		sizes.sort( (a,b)->Reflect.compare(a,b) );
		for(s in sizes)
			jGridSize.append('<option value="$s">$s px</option>');
		var defSize = editor.curLayerDef!=null ? editor.curLayerDef.gridSize : sizes[0];
		jGridSize.val( Std.string(defSize) );
		jGrid.change( _->updateState() );

		jConfirm.click( _->export() );
		jContent.find("button.cancel").click( _->close() );

		updateState();
	}


	function getCheckedLayerDefUids() : Array<Int> {
		var uids = [];
		jContent.find("ul.layerList input:checked").each( (i,e)->{
			uids.push( Std.parseInt( new J(e).attr("layerDefUid") ) );
		});
		return uids;
	}

	inline function hasBg() : Bool return jContent.find("#exportPngBg").prop("checked")==true;
	inline function hasGrid() : Bool return jContent.find("#exportPngGrid").prop("checked")==true;

	function updateState() {
		jContent.find("#exportPngGridSize").prop("disabled", !hasGrid());

		// Nothing to draw at all
		jConfirm.prop("disabled", getCheckedLayerDefUids().length==0 && !hasBg() && !hasGrid());
	}


	function getStartDir() : String {
		var projectDir = project.filePath.directory;
		var dir = settings.getUiDir(UI_DIR_ID, projectDir);
		return dir!=null && NT.fileExists(dir) ? dir : projectDir;
	}


	function export() {
		var defaultPath = getStartDir() + "/" + level.identifier + ".png";

		// Note: if the user cancels the system dialog, the callback isn't called and this dialog just stays open.
		dn.js.ElectronDialogs.saveFileAs([".png"], defaultPath, (filePath:String)->{
			if( isClosing() || destroyed )
				return;

			var fp = dn.FilePath.fromFile(filePath);
			if( fp.extension==null || fp.extension.toLowerCase()!="png" )
				fp = dn.FilePath.fromFile(filePath+".png");

			// Render
			var res = display.LevelPngRenderer.render(level, {
				layerDefUids: getCheckedLayerDefUids(),
				includeBg: hasBg(),
				gridSize: hasGrid() ? Std.parseInt( jContent.find("#exportPngGridSize").val() ) : null,
			});
			if( res.error!=null || res.bytes==null ) {
				N.error( res.error!=null ? res.error : L.t._("Failed to render the level.") );
				return;
			}

			// Write file (don't leave a broken new file behind in case of failure)
			var existed = NT.fileExists(fp.full);
			try {
				NT.writeFileBytes(fp.full, res.bytes);
			}
			catch(e:Dynamic) {
				if( !existed && NT.fileExists(fp.full) )
					try NT.removeFile(fp.full) catch(_) {}
				N.error( L.t._("Could not write the file: ::err::", { err:Std.string(e) }) );
				return;
			}

			settings.storeUiDir(UI_DIR_ID, fp.directory);
			close();

			if( res.missingTilesetLayers.length>0 )
				N.warning(
					L.t._("Exported: ::file::", { file:fp.fileWithExt }),
					L.t._("Warning: missing tileset image in layer(s) ::layers::", { layers:res.missingTilesetLayers.join(", ") })
				);
			else
				N.success( L.t._("Exported: ::file::", { file:fp.fileWithExt }) );
		});
	}
}
