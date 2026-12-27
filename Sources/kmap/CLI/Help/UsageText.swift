/// The help text. Its commands and build flags match the README, by test.
enum UsageText {
    static let whole = """
        kmap — OpenStreetMap to Garmin

        Help and state
          kmap                          launches the interactive interface
          kmap --help                   this guide
          kmap --version                current version
          kmap doctor                   reports on the toolchain
          kmap install [tool]           installs missing tools; `kmap install java --download`
                                        fetches kmap's own JDK even where a package manager exists

        Regions and builds
          kmap regions [id|query]       no argument — the continents; a region's id opens it and
                                        lists its sub-regions; any other word searches
          kmap build <region-id>[+<region-id>…] [options]
                                        builds a map; several ids joined with + become one
                                        seamless map
          kmap dem-cost <region>[+<region>…] [--sources=<list>]
                                        what the elevation download will weigh, per source,
                                        before any build
          kmap fetch-dem <cell> [--source view1|view3]
                                        fetch elevation tiles without building anything;
                                        a cell is named by its south-west corner: N44E034

        Options for every command
          --json                        one JSON object per line on stdout for driving kmap from
                                        another program: the command's result, and for a build
                                        the log and the progress as they happen. Nothing else
                                        is printed
          --verbose                     shows details that usually go only to the log file

        Build options
          A command-line build uses only the options given: everything else is off.
          --profile enables everything stored in a saved profile, while an option
          overrides one specific setting. An unknown value, such as a style that doesn't exist
          or a number out of range, stops the build instead of silently replacing it with a
          default value.

          --profile=<name>              starts from this profile's settings. Read-only: no build
                                        ever changes a profile
          --style=<id>                  style id, from `kmap styles`. Without it your device
                                        uses its built-in colours
          --contours, --no-contours     contour lines
          --interval=<metres>           contour interval
          --dem, --no-dem               the DEM layer — shaded relief and the elevation profile
          --summits, --no-summits       lifts the DEM at each summit to its OSM height. On with
                                        --dem unless switched off
          --sources=<list>              elevation sources, tried in order — each fills only what
                                        the ones before it lack. Default
                                        copernicus1,copernicus3 (global); view1,view3
                                        is Viewfinder; fabdem1 is Copernicus with forests and
                                        buildings removed, 60S to 80N, non-commercial use
                                        only; gedtm1 is OpenGeoHub's bare-earth model,
                                        65S to 85N
          --levels=<plan>               how many zoom levels the map has: standard or smooth
          --labels=<language>           which OSM name tag to label with: local, ru or en
          --code-page=<n>               code page of the map, a number or auto: 1252 western
                                        Europe, 1251 Cyrillic; with auto it is chosen by
                                        region. With a wrong value names are transliterated to
                                        Latin without a warning
          --family-id=<n>               Garmin family id; two maps with the same id hide each
                                        other
          --map-name=<text>             map name on the device and in file names: up to 30
                                        Latin letters, digits, spaces and - _ . , ' ( ) & + !
                                        Default kmap
          --route, --no-route           routing data
          --repair-ends, --no-repair-ends
                                        fills gaps OSM left between road ends
          --repair-radius=<m>           how far apart two ends may be and still get joined.
                                        Default 5
          --index, --no-index           the searchable address and POI index
          --word-index, --no-word-index find a street by any word of its name.
                                        --lean-index is the old name for --no-word-index
          --house-numbers, --no-house-numbers
                                        house numbers in the address index
          --sea, --no-sea               generated coastlines
          --zoom-plan=<name>            which zoom level each kind of feature appears at, from
                                        a plan made in the interface
          --descriptions[=CARRIER]      field of the object card for OSM `description` texts:
                                        phone, street, region, postcode, in-name, or off
          --custom-pois, --no-custom-pois
                                        also write a .gpi with everything that has a
                                        description
          --hide=a,b,c                  leaves features off the map — benches, phones, power
                                        lines… ids from `kmap hideable`
          --theme=<scheme>              which of the style's two colour schemes to pack: all,
                                        day or night
          --overlap=<units>             let tiles paint a little past their frame — hides tile
                                        seams; in steps of 128; needs the mkgmap patch
                                        (experimental)
          --land-overlap=<units>        the same for the land layer alone. Never more than
                                        --overlap
          --split=<mode>                how the output is cut into files: fit, region, country
                                        or custom
          --parts=<n>                   how many files, with --split=custom
          --format=<kind>               what to write: img for the device, gmap for BaseCamp
                                        on the computer, or both
          --max-nodes=<n>               nodes per tile; fewer nodes means more, smaller tiles
          --out=<dir>                   where the finished map goes
          --work=<dir>                  scratch folder
          --keep-work                   keeps the intermediate files
          --heap=<GB>                   memory for the compilers, this build only
          --connections=<n>             download streams, 1–16, this build only
          --memory=<GB>                 assumes the machine has this much memory and runs
                                        fewer jobs at once

        Styles and profiles
          kmap styles                   lists available styles
          kmap profiles                 lists the profiles for --profile
          kmap profiles show <name>     all options of a profile
          kmap profiles new <name> [build options]
                                        creates a profile; the options are `kmap build`'s own
          kmap profiles set <name> [build options]
                                        changes a profile, with the same options
          kmap profiles copy <name> <new-name>
          kmap profiles rename <name> <new-name>
          kmap profiles delete <name>   the last one stays, the build form needs one
          kmap profiles use <name>      the profile selected when the interface starts
          kmap hideable [filter]        lists what --hide can remove from the map

        Looking inside a finished map
          kmap verify [<img>…]          checks built maps before copying them to the device;
                                        without a path, every map in the output folder
          kmap coverage <img> [--step 0.25] [--quiet]
                                        the holes between the tiles of a map
          kmap typinfo <img>            the sub-files, zoom levels and TYP of a Garmin .img
          kmap typdump <typ|img> [--polygons] [--lines] [--points] [--draw-order] [--all]
                       [--type=0xNN]
                                        decodes a TYP: colours, patterns, labels, draw order
          kmap typgen <palette.txt> [--fid=N] [--out=FILE]
                                        writes out the TYP source of a built-in palette
          kmap extract-typ <img> [--out=DIR] [--force]
                                        pulls the TYP out of a map so you can reuse or edit it
          kmap recover <map.img> [--extract=FILE.pbf]… [--more] [--out=STYLE.txt]
                       [--attach] [--sheet=FILE]
                                        recovers the style of a third-party map from OSM
                                        data: the icons and patterns of the map are assigned
                                        to the type codes of kmap. --out writes the style,
                                        --attach adds it to the TYP library (as a new style
                                        if the style there was edited), --sheet writes the
                                        reassignment list. Without --extract the cached
                                        extracts are read, and regions are downloaded if the
                                        extracts cover too little of the map. With --more
                                        the regions that may identify the remaining codes
                                        are downloaded too: the style is more exact, the run
                                        is longer
          kmap recover-check <original.img> <rebuilt.img> [--extract=FILE.pbf]…
                                        compares two maps tag by tag — the full test of a
                                        recovery, every meaning before and after
          kmap img-elements <map.img> --out <dump.bin> [--ground S,W,N,E]… [--extended]
                       [--coarse] [--res=N]
                                        dumps a map's drawn elements, the ground `recover`
                                        reads; --coarse reads the zoomed-out levels, --res=N
                                        whatever is drawn at that resolution

        Pipeline steps individually
        split, contours, repair-roads, burn-peaks, make-gpi and osm-scan print all their
        options when run without arguments.

          kmap split <extract.osm.pbf>… --output-dir <dir> [--mapid N]
                                        cut an extract, or several as 1 map, into tiles
          kmap contours <tile.hgt> [--step 20] [--out <file.pbf>] [--clip S,W,N,E]
                                        trace one elevation tile; tracer diagnostics:
                                        --raw --no-split --flatness D --dump-paths F
                                        --deviation --collinear --lengths --per-level
          kmap repair-roads <in.osm.pbf> <out.osm.pbf> [--sources=<list>]
                                        the road-repair pass on its own; with --sources the
                                        elevation data are the same as in a build with them
          kmap burn-peaks --pbf <extract> --hgt-dir <dir> --out <dir>
                                        raise summits in the elevation tiles to their OSM height
          kmap make-gpi <extract> <out.gpi>
                                        the Custom POI file on its own
          kmap osm-scan <file.osm.pbf>  count the contents of an extract
          kmap tif <file.tif> [--dump <out.f32>]
                                        read a GeoTIFF elevation tile
          kmap tif2hgt <cell> --dir <tiles> --out <file.hgt>
                                        turn GeoTIFF tiles into one .hgt cell
          kmap hideable --regenerate [--out FILE] [--points FILE]
                                        rebuild the hide catalogue from the style
          kmap embed-assets [--assets DIR] [--out FILE]
                                        fold Assets/ back into the source (developers)

        Examples
          kmap build austria
          kmap build austria --parts=2 --contours --interval=10
          kmap build austria --profile="GPSMap 67"
          kmap build monaco --no-dem --no-contours
        """
}
