#define ITEM_MOTION_TAG "item_motion"

/// Only items in flight or resting in a thrown pose need a snapshot.
/obj/item
	var/datum/item_motion/item_motion
	/// Optional profile path. Null selects a profile by weight.
	var/motion_type

/obj/item/Moved(atom/old_loc, movement_dir, forced = FALSE, list/old_locs)
	if(item_motion && (forced || !throwing || !isturf(loc)))
		reset_item_motion()
	return ..()

/obj/item/proc/reset_item_motion()
	if(!item_motion)
		return
	animate(src, tag = ITEM_MOTION_TAG)
	pixel_x = item_motion.start_x
	pixel_y = item_motion.start_y
	transform = item_motion.start_transform
	item_motion = null

/obj/item/proc/get_motion_type()
	if(motion_type)
		return motion_type
	switch(w_class)
		if(WEIGHT_CLASS_TINY, WEIGHT_CLASS_SMALL)
			return /datum/item_motion/light
		if(WEIGHT_CLASS_BULKY)
			return /datum/item_motion/long
		if(WEIGHT_CLASS_HUGE to INFINITY)
			return /datum/item_motion/heavy
	return /datum/item_motion

/// Preserve the original throw path, including its opt-out for custom weapons.
/obj/item/proc/start_item_motion(atom/target, range, speed, gravity)
	if(anchored || !isturf(loc) || (item_flags & ITEM_ABSTRACT) || gravity <= 0 || isspaceturf(loc))
		return FALSE
	var/profile = get_motion_type()
	if(!profile)
		return FALSE
	var/dx = target.x - x
	var/dy = target.y - y
	var/distance = sqrt(dx*dx + dy*dy)
	if(!distance)
		return TRUE
	item_motion = new profile(src, dx)
	// throw_at advances one cardinal step at a time, including on diagonals.
	var/steps = (abs(dx) + abs(dy)) * min(1, range / distance)
	var/duration = clamp(steps / max(speed, 1), 1.2, 10)
	item_motion.fly(src, duration, gravity)
	return TRUE

/obj/item/proc/finish_item_motion(turf/origin, speed)
	var/dx = x - origin.x
	var/dy = y - origin.y
	var/distance = sqrt(dx*dx + dy*dy)
	if(!distance)
		reset_item_motion()
		return
	var/impulse = clamp(0.46 + 0.16 * speed + 0.05 * min(distance, 6), 0.55, 1.2)
	item_motion.land(src, dx / distance, dy / distance, impulse)

/obj/item/proc/animate_magazine_ejection(facing)
	if(anchored || !isturf(loc) || isspaceturf(loc) || get_gravity() <= 0)
		return
	reset_item_motion()
	var/angle = dir2angle(facing) + pick(-1, 1) * rand(48, 110)
	var/dx = sin(angle)
	var/dy = cos(angle)
	item_motion = new /datum/item_motion/magazine(src, dx)
	item_motion.impact_angle = rand(65, 205)
	item_motion.land(src, dx, dy, randfloat(0.8, 1.25), ejected = TRUE)

/// Distances in pixels, angles in degrees, times in deciseconds. No reference
/// back to the item, no timers and no processing after queuing the animation.
/datum/item_motion
	var/start_x
	var/start_y
	var/matrix/start_transform
	var/started
	var/handedness
	var/impact_angle
	var/travel = 7
	var/rebound = 2
	var/bounces = 1
	var/spin_rate = 62
	var/roll_per_pixel = 4
	var/rock = 4
	var/lift = 6
	var/slide_delay = 0

/datum/item_motion/New(obj/item/subject, dx)
	start_x = subject.pixel_x
	start_y = subject.pixel_y
	start_transform = matrix(subject.transform)
	started = world.time
	handedness = dx ? SIGN(dx) : pick(-1, 1)

/datum/item_motion/proc/pose(angle)
	var/matrix/result = matrix(start_transform)
	result.Turn(angle * handedness)
	return result

/datum/item_motion/proc/fly(obj/item/subject, duration, gravity)
	impact_angle = spin_rate * duration * randfloat(0.85, 1.15)
	var/height = min(12, lift * sqrt(duration / (3 * max(gravity, 0.25))))
	// Keep adjacent rotations below 180 degrees to avoid reversing mid-turn.
	var/frames = max(4, CEILING(abs(impact_angle) / 120, 1))
	for(var/i in 1 to frames)
		var/fraction = i / frames
		var/arc = 4 * height * fraction * (1 - fraction)
		animate(subject, tag = ITEM_MOTION_TAG, flags = i == 1 ? NONE : ANIMATION_CONTINUE, time = duration / frames, pixel_y = start_y + round(arc, 1), transform = pose(impact_angle * fraction))

/datum/item_motion/proc/land(obj/item/subject, dx, dy, impulse, ejected = FALSE)
	apply_surface(subject.loc)
	var/distance = min(14, travel * impulse * randfloat(0.88, 1.12))
	var/height = rebound * impulse
	var/duration = 1.6 + distance * 0.33 + slide_delay
	var/contact = ejected ? min(3, distance * 0.45) : 0
	var/turn_angle = (distance - contact) * roll_per_pixel
	if(ejected)
		subject.pixel_y = start_y + 8
		animate(subject, tag = ITEM_MOTION_TAG, time = 0.7, easing = QUAD_EASING | EASE_OUT, pixel_x = start_x + round(dx * 2, 1), pixel_y = start_y + 10, transform = pose(impact_angle * 0.4))
		animate(time = 1.2, easing = QUAD_EASING | EASE_IN, pixel_x = start_x + round(dx * contact, 1), pixel_y = start_y + round(dy * contact, 1), transform = pose(impact_angle))
	else if(started == world.time)
		// Preserve a short arc even when the entire throw fits in one tick.
		animate(subject, tag = ITEM_MOTION_TAG, time = 0.6, pixel_y = start_y + round(lift * 0.6, 1), transform = pose(impact_angle * 0.5))
		animate(time = 0.6, pixel_y = start_y, transform = pose(impact_angle))
	else
		animate(subject, tag = ITEM_MOTION_TAG, time = 0.3, pixel_y = start_y, transform = pose(impact_angle))

	// Sample a decelerating horizontal path at the apex and end of each hop.
	var/elapsed = 0
	var/hop_time = duration * 0.36
	for(var/i in 1 to bounces)
		if(height < 0.75)
			break
		for(var/phase in 1 to 2)
			elapsed += hop_time * 0.5
			var/progress = 1 - (1 - elapsed / duration) ** 2
			var/offset = contact + (distance - contact) * progress
			var/arc = phase == 1 ? height : 0
			animate(time = hop_time * 0.5, pixel_x = start_x + round(dx * offset, 1), pixel_y = start_y + round(dy * offset + arc, 1), transform = pose(impact_angle + turn_angle * progress))
		height *= 0.48
		hop_time *= 0.65

	var/final_angle = impact_angle + turn_angle
	animate(time = duration - elapsed, easing = QUAD_EASING | EASE_OUT, pixel_x = start_x + round(dx * distance, 1), pixel_y = start_y + round(dy * distance, 1), transform = pose(final_angle + rock))
	if(rock)
		animate(time = 0.7, easing = SINE_EASING, transform = pose(final_angle - rock * 0.3))
		animate(time = 0.6, easing = SINE_EASING, transform = pose(final_angle))

/datum/item_motion/light
	travel = 9
	spin_rate = 90

/datum/item_motion/long
	travel = 4.5
	spin_rate = 27
	rebound = 1
	roll_per_pixel = 2
	lift = 4

/datum/item_motion/heavy
	travel = 2.5
	spin_rate = 14
	bounces = 0
	roll_per_pixel = 1
	rock = 1
	lift = 3


/datum/item_motion/rolling
	travel = 12.5
	rebound = 4.5
	bounces = 3
	spin_rate = 96
	roll_per_pixel = 13
	rock = 6

/datum/item_motion/cylinder
	travel = 10
	rebound = 3
	bounces = 2
	spin_rate = 80
	roll_per_pixel = 9
	rock = 7

/datum/item_motion/magazine
	travel = 8.5
	rebound = 3
	bounces = 2
	spin_rate = 85
	roll_per_pixel = 6
	rock = 5

/datum/item_motion/helmet
	travel = 7
	rebound = 3
	bounces = 2
	spin_rate = 45
	roll_per_pixel = 7
	rock = 10

/datum/item_motion/box
	travel = 5
	rebound = 1.5
	spin_rate = 36
	roll_per_pixel = 2

/datum/item_motion/soft
	travel = 2
	bounces = 0
	spin_rate = 35
	roll_per_pixel = 0
	rock = 0

/datum/item_motion/soft/paper
	travel = 4
	lift = 9

// Paper flutters as it loses height instead of turning end over end.
/datum/item_motion/soft/paper/fly(obj/item/subject, duration, gravity)
	impact_angle = rand(-18, 18)
	var/height = min(12, lift / sqrt(gravity))
	animate(subject, tag = ITEM_MOTION_TAG, time = duration * 0.35, pixel_y = start_y + round(height, 1), transform = pose(24), easing = SINE_EASING | EASE_OUT)
	animate(time = duration * 0.35, pixel_y = start_y + round(height * 0.65, 1), transform = pose(-22), easing = SINE_EASING)
	animate(time = duration * 0.3, pixel_y = start_y, transform = pose(impact_angle), easing = SINE_EASING | EASE_IN)

/obj/item/explosive/grenade
	motion_type = /datum/item_motion/rolling

/obj/item/explosive/grenade/flare
	motion_type = /datum/item_motion/cylinder

/obj/item/reagent_containers/cup/bottle
	motion_type = /datum/item_motion/cylinder

/obj/item/reagent_containers/cup/glass/bottle
	motion_type = /datum/item_motion/cylinder

/obj/item/reagent_containers/cup/soda_cans
	motion_type = /datum/item_motion/cylinder

/obj/item/ammo_magazine
	motion_type = /datum/item_motion/magazine

/obj/item/weapon/gun/get_motion_type()
	if(gun_skill_category == SKILL_HEAVY_WEAPONS || gun_skill_category == SKILL_SMARTGUN)
		return /datum/item_motion/heavy
	return ..()

/obj/item/weapon/gun/launcher
	motion_type = /datum/item_motion/heavy

/obj/item/weapon/gun/grenade_launcher
	motion_type = /datum/item_motion/heavy

/obj/item/weapon/gun/rifle
	motion_type = /datum/item_motion/long

/obj/item/weapon/gun/pistol
	motion_type = /datum/item_motion

/obj/item/weapon/combat_knife
	motion_type = /datum/item_motion/light

/obj/item/tool
	motion_type = /datum/item_motion

/obj/item/storage/box
	motion_type = /datum/item_motion/box

/obj/item/storage/firstaid
	motion_type = /datum/item_motion/box

/obj/item/storage/backpack
	motion_type = /datum/item_motion/soft

/obj/item/clothing
	motion_type = /datum/item_motion/soft

/obj/item/clothing/head/helmet
	motion_type = /datum/item_motion/helmet

/obj/item/clothing/suit/armor
	motion_type = /datum/item_motion/heavy

/obj/item/paper
	motion_type = /datum/item_motion/soft/paper

// These items have their own movement or impact behaviour.
/obj/item/clothing/mask/facehugger/get_motion_type()
	return null

/obj/item/explosive/grenade/spawnergrenade/smartdisc/get_motion_type()
	return null

/obj/item/weapon/twohanded/spear/get_motion_type()
	return null

/obj/item/reagent_containers/food/drinks/cans
	motion_type = /datum/item_motion/cylinder

/// Modify only this landing. Metal decks use the unmodified profile.
/datum/item_motion/proc/apply_surface(turf/floor)
	if(iswater(floor))
		travel *= 0.2
		bounces = 0
		rock = 0
	else if(istype(floor, /turf/open/floor/plating/icefloor) || istype(floor, /turf/open/floor/plating/ground/ice))
		travel *= 1.75
		slide_delay = 2
	else if(istype(floor, /turf/open/floor/plating/ground/concrete) || istype(floor, /turf/open/floor/plating/ground/desertdam/asphalt))
		travel *= 0.8
		rebound *= 0.8
	else if(istype(floor, /turf/open/ground/grass) || istype(floor, /turf/open/floor/grass) || istype(floor, /turf/open/floor/plating/ground/snow))
		travel *= 0.35
		bounces = 0
		rock *= 0.3
	else if(istype(floor, /turf/open/beach/sand) || istype(floor, /turf/open/floor/plating/ironsand) || istype(floor, /turf/open/floor/plating/ground))
		travel *= 0.5
		rebound *= 0.3

#undef ITEM_MOTION_TAG
