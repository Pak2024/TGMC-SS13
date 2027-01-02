/// One step at speed 3 resolves synchronously, including impact and stop_throw.
/datum/unit_test/item_motion/Run()
	var/obj/item/subject = allocate(/obj/item)
	var/turf/origin = subject.loc
	var/turf/destination = get_step(origin, EAST)
	subject.pixel_x = -2
	subject.pixel_y = 3
	subject.transform = matrix().Scale(1.5)
	subject.throw_at(destination, 1, 3, spin = TRUE)
	TEST_ASSERT_EQUAL(subject.loc, destination, "Slide changed the landing turf")
	TEST_ASSERT_NOTNULL(subject.item_motion, "Short throw skipped its landing animation")
	TEST_ASSERT(subject.pixel_x > -2 && subject.pixel_x <= 12, "Slide must follow the throw and remain inside the tile")
	TEST_ASSERT_EQUAL(subject.pixel_y, 3, "An eastward throw drifted vertically")

	subject.throw_at(origin, 1, 3, spin = TRUE)
	TEST_ASSERT_EQUAL(subject.loc, origin, "Return throw missed the original turf")
	TEST_ASSERT(subject.pixel_x < -2, "Throwing again accumulated the previous slide")
	subject.forceMove(destination)
	TEST_ASSERT_NULL(subject.item_motion, "Forced movement left an active animation")
	TEST_ASSERT_EQUAL(subject.pixel_x, -2, "Forced movement did not restore the pixel offset")
	TEST_ASSERT_EQUAL(subject.pixel_y, 3, "Forced movement did not restore the pixel offset")
	TEST_ASSERT_EQUAL(subject.transform.a, 1.5, "Lost original scaling")

	subject.throw_at(origin, 1, 3, spin = FALSE)
	TEST_ASSERT_NULL(subject.item_motion, "Custom non-spinning throws must keep their own visuals")
	subject.animate_magazine_ejection(NORTH)
	TEST_ASSERT_NOTNULL(subject.item_motion, "Magazine ejection was skipped")
	subject.reset_item_motion()
	TEST_ASSERT_EQUAL(subject.pixel_x, -2, "Ejection reset lost the original pose")
	TEST_ASSERT_EQUAL(subject.pixel_y, 3, "Ejection reset lost the original pose")
	TEST_ASSERT_EQUAL(subject.transform.a, 1.5, "Ejection reset lost the original pose")
