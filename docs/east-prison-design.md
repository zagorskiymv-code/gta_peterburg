# A brick landmark for the east quarter

The fictional prison borrows the exposed red masonry and the silhouettes of two cross-shaped wings from the exterior of Saint Petersburg’s old Kresty. The [Saint Petersburg heritage committee’s description and photographs](https://www.gov.spb.ru/gov/otrasl/c_govcontrol/news/308595/) were used for this visual reference. The site, scale and playable spaces are original to the game, not a reconstruction.

From the street, walk through the open brick portal. The eastern wing has a signed, open guardroom with benches, a ledger desk, a lantern and a real barred window onto the yard. The other rooms are solid exterior scenery. Three unarmed soldiers occupy the yard and two the guardroom; three move on short routes. There is no mission or entry prompt.

The barred facades use material/LOD batches instead of one node per bar; the shafts and ridges have finite collision. The guards reuse the existing citizen rig, crowd LOD and clothes, and sleep outside the area. Interior dressing and the single shadowless local light also stream out. Test: `godot --headless --path . --fixed-fps 60 --script res://scripts/tools/test_east_prison.gd`.
