extends SceneTree
## All fixtures live under a unique test directory, never the player's slots.
const ARCHIVE := preload("res://scenes/gameplay/journey_archive.gd")
const SAVE := preload("res://scenes/gameplay/journey_save.gd")
const DISK := preload("res://scenes/gameplay/journey_disk.gd")
var failed := 0
var checks := 0
var base := ""


func _initialize() -> void:
	base = "user://archive_test_%s_%s" % [OS.get_process_id(),Time.get_ticks_usec()]
	_legacy_formats()
	_fallbacks()
	_interruption()
	_archive_actions()
	_disk_errors()
	_malformed()
	print("ARCHIVE_MIGRATION_", "PASS" if failed == 0 else "FAIL"," checks=",checks," failed=",failed)
	quit(0 if failed == 0 else 1)


func check(value: bool, step: String) -> void:
	checks += 1
	if not value:
		failed += 1
		printerr("FAIL ",step)


func fixture(name: String) -> RefCounted:
	var folder := base.path_join(name)
	check(DirAccess.make_dir_recursive_absolute(folder) == OK,"create isolated test folder")
	return ARCHIVE.new(folder.path_join("journeys"),folder.path_join("legacy.json"))


func data(scene: String, learned := true) -> Dictionary:
	var save := {"blueprint_known":true, "pulse_learned":learned,"workshop_seen":true,
		"ducts":["duct_arrival"],"explored":[[11, 5]],"first_level_cleared":scene!=SAVE.SCENE}
	if scene != SAVE.SCENE:
		save.snapshot = {"player":{"health":3,"global_position":[2140,590]},
			"enemies":{},"room":{"right_gantry":{"heavy":true}}}
		save.spine_flow = {"hauler_first_cleared":true,"ammo":2}
		if scene == SAVE.THORAX: save.thorax_flow = {"phase":"running"}
	return save


func _legacy_formats() -> void:
	for scene in [SAVE.SCENE,SAVE.SPINE,SAVE.THORAX,SAVE.CORE]:
		var archive = fixture(scene.get_file())
		var original: String = archive._legacy
		check(SAVE.write_save(original,data(scene),scene)==OK,"seed old "+scene)
		var bytes := FileAccess.get_file_as_bytes(original)
		check(archive.setup()==OK,"migrate "+scene)
		check(archive.latest()==1 and archive.slots()[0].status=="valid","slot 01 chosen")
		var migrated := SAVE.read_save(archive.path(1))
		check(migrated.get("slot_id")==1 and migrated.get("scene")==scene and migrated.get("play_seconds")==0,"metadata")
		check(migrated.get("saved_at")==SAVE.read_save(original).saved_at,"date preserved")
		check(FileAccess.get_file_as_bytes(original)==bytes,"original unchanged")
		if scene == SAVE.THORAX: check(migrated.snapshot.room.right_gantry.heavy,"gantry layout")
		check(archive.delete_slot(1)==OK,"explicit deletion")
		var again := ARCHIVE.new(archive._root,original)
		check(again.setup()==OK and again.latest()==0,"deleted journey not imported again")
		check(FileAccess.get_file_as_bytes(original)==bytes,"old file retained after deletion")


func _fallbacks() -> void:
	for missing in [false,true]:
		var a = fixture("fallback"+str(missing))
		var old: String = a._legacy
		check(SAVE.write_save(old+".bak",data(SAVE.SPINE),SAVE.SPINE)==OK,"valid old backup")
		var hash := FileAccess.get_sha256(old+".bak")
		if not missing: DISK.write_checked(old,"{invalid".to_utf8_buffer())
		check(a.setup()==OK and a.latest()==1 and a.slots()[0].data.scene==SAVE.SPINE,"legacy backup imported")
		check(FileAccess.get_sha256(old+".bak")==hash,"backup untouched")
		check(not FileAccess.file_exists(old) if missing else FileAccess.get_file_as_string(old)=="{invalid","old main untouched")
	var archive = fixture("occupied")
	check(archive.setup()==OK,"reserve slots")
	check(SAVE.write_save(archive.path(1),data(SAVE.SCENE))==OK,"occupied 1")
	check(SAVE.write_save(archive._legacy,data(SAVE.CORE),SAVE.CORE)==OK,"old core")
	check(archive.setup()==OK and archive.slots()[1].data.scene==SAVE.CORE,"alternate slot")
	check(archive.slots()[0].data.scene==SAVE.SCENE,"do not overwrite")
	var full = fixture("full")
	check(full.setup()==OK,"reserve full")
	for id in ARCHIVE.IDS: check(SAVE.write_save(full.path(id),data(SAVE.SCENE))==OK,"pre-existing")
	check(SAVE.write_save(full._legacy,data(SAVE.SPINE),SAVE.SPINE)==OK,"old save with full archive")
	check(full.setup()==OK and full.migration_state=="full","full archive")
	for slot in full.slots(): check(slot.data.scene==SAVE.SCENE,"preserve all slots")
	check(full.delete_slot(2)==OK and full.setup()==OK and full.slots()[1].status=="empty","full then deleted stays empty")


func _malformed() -> void:
	var a = fixture("types")
	check(a.setup()==OK,"test type validation")
	var normal := data(SAVE.THORAX)
	normal.merge({"scene":SAVE.THORAX,"saved_at":"2026-01-01 00:00:00","version":2})
	for wrong in [{}, [], null]:
		for field in ["scene","version","first_level_cleared","saved_at","snapshot","abdomen_checkpoint",
				"achievements","spine_flow","thorax_flow","thorax_entry","progress","nested"]:
			var bad := normal.duplicate(true)
			match field:
				"progress": bad.thorax_flow.phase = wrong
				"nested": bad.snapshot.room.right_gantry.heavy = wrong
				"spine_flow","thorax_flow","thorax_entry": bad[field] = "invalid" if wrong is Dictionary else wrong
				"achievements": bad[field] = ["legitimate", {}] if wrong is Array else wrong
				_: bad[field] = wrong
			check(DISK.write_checked(a.path(1),JSON.stringify(bad).to_utf8_buffer())==OK,"seed malformed field")
			check(a.slots()[0].status=="corrupt","reject malformed "+field)
	normal.preview_id = []
	check(DISK.write_checked(a.path(1),JSON.stringify(normal).to_utf8_buffer())==OK,"invalid thumbnail")
	check(a.slots()[0].status=="valid","progress independent of thumbnail")


func _interruption() -> void:
	var a = fixture("interrupted")
	check(SAVE.write_save(a._legacy,data(SAVE.SCENE))==OK,"migration source")
	check(a.setup()==OK,"install")
	# The slot was published, but the index write never completed.
	check(SAVE.erase(a._index)==OK,"remove only test metadata")
	check(a.setup()==OK and a.slots()[1].status=="empty","no duplicate")
	var file: String = a.path(1)
	var before := FileAccess.get_file_as_bytes(file)
	# Simulate an interruption after publishing one of two staged files.
	check(DISK.write_checked(file+".txn","11".to_utf8_buffer())==OK,"journal")
	check(DirAccess.rename_absolute(file,file+".previous")==OK,"saved previous")
	check(DISK.write_checked(file,"uncommitted".to_utf8_buffer())==OK,"partial publication")
	check(a.setup()==OK and a.slots()[0].status=="valid","restart rolls back")
	check(FileAccess.get_file_as_bytes(file)==before and not FileAccess.file_exists(file+".txn"),"exact prior version")
	check(DISK.write_checked(a._index,"invalid".to_utf8_buffer())==OK,"damage test index")
	check(a.delete_slot(1)==OK and a.setup()==OK and a.latest()==0,"migration marker also backed up")


func _archive_actions() -> void:
	var a = fixture("actions")
	check(a.setup()==OK,"initialize actions")
	check(a.path(0)=="" and a.path(4)=="" and a.delete_slot(-1)!=OK,"invalid slots rejected")
	check(SAVE.write_save(a.path(1),data(SAVE.THORAX),SAVE.THORAX)==OK,"source")
	check(a.copy_slot(1,1)!=OK and a.copy_slot(1,2)==OK,"copy and reject self")
	check(a.slots()[1].data.slot_id==2 and a.slots()[1].data.snapshot.room.right_gantry.heavy,"target metadata")
	check(a.mark_played(2)==OK and a.mark_played(1)==OK and a.latest()==1,"last played")
	check(a.copy_slot(1,2)!=OK and a.copy_slot(1,2,true)==OK and a.latest()==1,"confirmed overwrite only")
	check(SAVE.write_save(a.path(1),data(SAVE.SCENE,false))==OK,"edit source only")
	check(a.slots()[1].data.scene==SAVE.THORAX,"independent copy")
	var target: String = a.path(2)
	check(DISK.write_checked(target,"broken".to_utf8_buffer())==OK,"break test save")
	check(a.slots()[1].status=="recoverable" and FileAccess.get_file_as_string(target)=="broken","read does not overwrite")
	check(a.recover(2)==OK and a.slots()[1].data.scene==SAVE.THORAX,"explicit recovery")
	check(FileAccess.get_file_as_string(target+".corrupt")=="broken","damaged bytes retained")
	check(DISK.write_checked(target,"broken".to_utf8_buffer())==OK and DISK.write_checked(target+".bak","broken".to_utf8_buffer())==OK,"both invalid")
	check(a.slots()[1].status=="corrupt" and a.latest()==1,"another slot continues")
	var note := target.get_base_dir().path_join("unrelated.txt")
	check(DISK.write_checked(note,"keep".to_utf8_buffer())==OK,"unrelated file")
	check(a.delete_slot(2)==OK and a.slots()[1].status=="empty","delete corrupted slot")
	check(FileAccess.get_file_as_string(note)=="keep" and a.latest()==1,"delete only recognized files")
	check(a.delete_slot(1)==OK and a.latest()==0,"all removed")


func _disk_errors() -> void:
	var a = fixture("blocked")
	check(a.setup()==OK,"initialize failure cases")
	check(SAVE.write_save(a.path(1),data(SAVE.SCENE))==OK,"source")
	check(SAVE.write_save(a.path(2),data(SAVE.SPINE),SAVE.SPINE)==OK,"destination")
	var source := FileAccess.get_sha256(a.path(1))
	var target := FileAccess.get_sha256(a.path(2))
	var block: String = a.path(2)+".bak.tmp"
	check(DirAccess.make_dir_absolute(block)==OK,"block staging")
	check(a.copy_slot(1,2,true)!=OK,"reject failed overwrite")
	check(FileAccess.get_sha256(a.path(1))==source and FileAccess.get_sha256(a.path(2))==target,"unchanged source and target")
	var migration = fixture("migration-write")
	check(migration.setup()==OK,"create archive")
	check(SAVE.write_save(migration._legacy,data(SAVE.CORE),SAVE.CORE)==OK,"legacy before interrupted marker")
	block = migration._index+".tmp"
	check(DirAccess.make_dir_absolute(block)==OK and migration.setup()!=OK,"index write failure")
	check(DirAccess.remove_absolute(block)==OK and migration.setup()==OK and migration.slots()[1].status=="empty","retry idempotent")
