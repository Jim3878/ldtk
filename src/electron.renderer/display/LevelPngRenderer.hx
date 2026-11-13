package display;

typedef LevelPngOptions = {
	var layerDefUids : Array<Int>; // layers to draw
	var includeBg : Bool; // bg color + bg image, transparent otherwise
	var gridSize : Null<Int>; // null = no grid overlay
}

typedef LevelPngResult = {
	var bytes : Null<haxe.io.Bytes>;
	var error : Null<String>;
	var missingTilesetLayers : Array<String>; // identifiers of drawn layers with a missing/unloaded tileset
}

/**
	Off-screen 1:1 render of a single level, close to what the editor shows (tiles, IntGrid cells,
	entity cores), but without any editor UI, parallax or zoom-dependent element.
**/
class LevelPngRenderer {

	public static function getMaxTextureSize() : Int {
		return try {
			var driver = Std.downcast( h3d.Engine.getCurrent().driver, h3d.impl.GlDriver );
			var v : Int = driver.gl.getParameter( js.html.webgl.GL.MAX_TEXTURE_SIZE );
			v>0 ? v : 4096;
		}
		catch(_) 4096;
	}


	public static function render(level:data.Level, opt:LevelPngOptions) : LevelPngResult {
		var out : LevelPngResult = { bytes:null, error:null, missingTilesetLayers:[] }

		var max = getMaxTextureSize();
		if( level.pxWid>max || level.pxHei>max ) {
			out.error = L.t._("This level (::w::x::h:: px) is larger than the maximum image size supported by your graphics card (::max:: px).", {
				w: level.pxWid,
				h: level.pxHei,
				max: max,
			});
			return out;
		}

		// Tile enum overlays are an editor-only helper: never export them
		var settings = App.ME.settings;
		var oldOverlays = settings.v.tileEnumOverlays;
		settings.v.tileEnumOverlays = false;

		var tex : h3d.mat.Texture = null;
		var lr = new LayerRender();
		try {
			tex = new h3d.mat.Texture(level.pxWid, level.pxHei, [Target]);

			// Background
			if( opt.includeBg )
				lr.renderBgToTexture(level, tex);
			else
				tex.clear(0x0, 0);

			// Layers
			level.iterateLayerInstancesBottomToTop( (li)->{
				if( li==null || !opt.layerDefUids.contains(li.layerDefUid) )
					return;

				switch li.def.type {
					case Entities:
						drawEntities(li, tex);

					case IntGrid, Tiles, AutoLayer:
						if( li.def.type!=IntGrid || li.def.isAutoLayer() ) {
							var td = li.getTilesetDef();
							if( td==null || !td.isAtlasLoaded() )
								out.missingTilesetLayers.push(li.def.identifier);
						}
						lr.render(li);
						var wrapper = new h2d.Object();
						wrapper.addChild(lr.root);
						lr.root.setPosition(0,0);
						lr.root.setScale(1);
						lr.root.alpha = li.def.displayOpacity;
						wrapper.drawTo(tex);
						wrapper.removeChildren();
				}
			});

			// Grid
			if( opt.gridSize!=null && opt.gridSize>1 )
				drawGrid(level, opt.gridSize, tex);

			out.bytes = tex.capturePixels().toPNG();
		}
		catch(e:Dynamic) {
			out.bytes = null;
			out.error = L.t._("Failed to render the level: ::err::", { err:Std.string(e) });
		}

		// Cleanup
		settings.v.tileEnumOverlays = oldOverlays;
		try lr.dispose() catch(_) {}
		if( tex!=null )
			tex.dispose();

		return out;
	}


	/** Only the entity "cores" (tile/shape) are drawn: no identifier, fields, or reference links. **/
	static function drawEntities(li:data.inst.LayerInstance, tex:h3d.mat.Texture) {
		if( li.entityInstances.length==0 )
			return;

		var wrapper = new h2d.Object();
		var layerRoot = new h2d.Object(wrapper);
		layerRoot.alpha = li.def.displayOpacity;
		for(ei in li.entityInstances) {
			var core = EntityRender.renderCore(ei, null, li.def, 1);
			core.wrapper.setPosition(ei.x, ei.y);
			layerRoot.addChild(core.wrapper);
		}
		wrapper.drawTo(tex);
		wrapper.remove();
	}


	/**
		1px lines on the left & top edges of each cell, starting from level origin.
		Drawn as filled rects (not strokes) to stay pixel-perfect, and horizontal lines skip
		the vertical ones so that the alpha is uniform everywhere.
	**/
	static function drawGrid(level:data.Level, size:Int, tex:h3d.mat.Texture) {
		var col = C.getPerceivedLuminosityInt( level.getBgColor() ) >= 0.5 ? 0x0 : 0xffffff;
		var g = new h2d.Graphics();
		g.beginFill(col, 0.3);

		// Verticals
		var x = 0;
		while( x<level.pxWid ) {
			g.drawRect(x, 0, 1, level.pxHei);
			x+=size;
		}

		// Horizontals
		var y = 0;
		while( y<level.pxHei ) {
			var x = 0;
			while( x<level.pxWid ) {
				var w = M.imin(size-1, level.pxWid-x-1);
				if( w>0 )
					g.drawRect(x+1, y, w, 1);
				x+=size;
			}
			y+=size;
		}

		g.endFill();
		g.drawTo(tex);
		g.remove();
	}
}
