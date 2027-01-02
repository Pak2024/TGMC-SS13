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
	var/frames = max(2, CEILING(abs(impact_angle) / 120, 1))
	for(var/i in 1 to frames)
		var/fraction = i / frames
		var/arc = 4 * height * fraction * (1 - fraction)
		animate(subject, tag = ITEM_MOTION_TAG, flags = i == 1 ? NONE : ANIMATION_CONTINUE, time = duration / frames, pixel_y = start_y + round(arc, 1), transform = pose(impact_angle * fraction))

/datum/item_motion/proc/land(obj/item/subject, dx, dy, impulse)
	var/distance = min(14, travel * impulse * randfloat(0.88, 1.12))
	var/height = rebound * impulse
	var/duration = 1.6 + distance * 0.33
	var/turn_angle = distance * roll_per_pixel
	// Short throws can finish within the same tick. Give the client a visible
	// arc before contact instead of replacing the entire flight with the slide.
	if(started == world.time)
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
			var/offset = distance * progress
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

#undef ITEM_MOTION_TAG
