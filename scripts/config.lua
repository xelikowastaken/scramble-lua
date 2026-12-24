
param = nil
heli_list = {"mh53", "ah64", "mi24", "ka52", "ka50", "uh60", "v22", "uh1", "ch47", "mi8", "mh6", "mi26", "ah1z", "206"}
plane_list = {"172", "f4", "lancaster", "f16", "su27", "su25"}
aircraft_order = {}

for i=1, #heli_list do
    table.insert(aircraft_order, heli_list[i])
end
for i=1, #plane_list do
    table.insert(aircraft_order, plane_list[i])
end

projectile_list = {
    ["agm65"] = {title = "AGM-65 Maverick", type = "missile", warhead = 57, interval = 2.5, thrust = 100, burn = 3, turn_accel = 240, turn_rate = 2.5, accuracy = 0.9, loft = true, lock = {range = 2000, min = 5, cone = 15}},
    ["agm114"] = {title = "AGM-114 Hellfire", type = "missile", warhead = 9, interval = 1.5, thrust = 130, burn = 2.5, turn_accel = 260, turn_rate = 3, accuracy = 0.9, loft = true, lock = {range = 1500, min = 5, cone = 15}},
    ["s8"] = {title = "S-8", type = "rocket", warhead = 3.6, interval = 0.1, thrust = 480, spread = 10, pods = {[12] = 16}, hold = true},
    ["hydra"] = {title = "Hydra-70", type = "rocket", warhead = 4.5, interval = 0.1, thrust = 500, spread = 8, pods = {[5] = 7, [12] = 16}, hold = true},
    ["at6"] = {title = "9K114 Shturm", type = "missile", warhead = 5.4, interval = 1, thrust = 150, turn_accel = 280, turn_rate = 3, accuracy = 0.85, single = true, lock = {range = 1000, min = 5, cone = 15}},
    ["vikhr"] = {title = "9K121 Vikhr", type = "missile", warhead = 8, interval = 1.5, thrust = 180, turn_accel = 320, turn_rate = 3, accuracy = 0.9, loft = true, lock = {range = 1500, min = 5, cone = 15}},
    ["igla"] = {title = "9K38 Igla", type = "missile", warhead = 1.17, interval = 1, thrust = 220, burn = 2, turn_accel = 360, accuracy = 0.75, lock = {range = 1200, min = 100, cone = 15}},
    ["aim9"] = {title = "AIM-9 Sidewinder", type = "missile", warhead = 9.4, interval = 1.2, thrust = 200, turn_accel = 450, accuracy = 0.95, lock = {range = 1500, min = 100, cone = 27}},
    ["aim7"] = {title = "AIM-7 Sparrow", type = "missile", weather = 0.4, warhead = 39, interval = 2, thrust = 170, burn = 3.5, turn_accel = 300, turn_rate = 2.5, accuracy = 0.7, lock = {range = 2500, min = 150, cone = 30}},
    ["r73"] = {title = "Vympel R-73", type = "missile", warhead = 7.4, interval = 1.2, thrust = 200, turn_accel = 550, turn_rate = 5, accuracy = 0.85, lock = {range = 1600, min = 100, cone = 45}},
    ["r27"] = {title = "Vympel R-27", type = "missile", weather = 0.4, warhead = 39, interval = 2, thrust = 175, burn = 3.5, turn_accel = 330, turn_rate = 2.8, accuracy = 0.75, lock = {range = 2500, min = 150, cone = 30}},
    ["b500"] = {title = "500LB Bomb", type = "bomb", warhead = 227, interval = 0.3, spread = 4, hold = true, blast = {count = 4, radius = 3.5, size = 2.5}},
    ["mk82"] = {title = "MK82 500LB Bomb", type = "bomb", warhead = 227, interval = 0.25, spread = 4, hold = true, blast = {count = 4, radius = 3.5, size = 2.5}},
    ["fab500"] = {title = "FAB-500", type = "bomb", warhead = 500, interval = 0.3, spread = 5, hold = true, blast = {count = 6, radius = 5.5, size = 3.5}},
}

aircraft_config = {
    ["172"] = {
        info = {maker = "Cessna", title = "Cessna 172 Skyhawk", length = 8.28, year = 1955, wip = false},
        flight = {terminal_velocity = 200, max_speed = 300, thrust = 0.45, stabilisation = 0.001},
        controls = {roll = 0.02, pitch = 0.007, yaw = 0.02, ground_yaw = 0.1},
        exhaust = {type = "piston", init = 0.1, final = 0, force = 1},
        path = "MOD/planes/172/",
        type = "plane",
    }, 
    ["f4"] = {
        info = {maker = "McDonnell Douglas", title = "F-4 Phantom II", length = 17.7, year = 1958, wip = false},
        flight = {terminal_velocity = 300, max_speed = 520, thrust = 0.86, stabilisation = 0.005},
        controls = {roll = 0.06, pitch = 0.03, yaw = 0.04, ground_yaw = 0.2},
        landing_order_index = {1, 2},
        exhaust = {type = "jet", init = 0.5, final = 0.1},
        path = "MOD/planes/f4/",
        flares = {salvos = 6, size = 10, interval = 0.1, pause = 1.5, dispensers = {
            {from = "below", z = 0.58, x = 0.4, pylon = true, eject = {6, -18, 2}, pair = true},
        }},
        type = "plane",
        loadout = {
            {"mk82_3_0"}, 
            {"aim9_2_0"}, 
            {"mk82_3_0"}, 
            {"aim7_1_0"},
            {"aim7_1_0"},
            {"mk82_3_0"}, 
            {"aim9_2_0"},
            {"mk82_3_0"}
        },
    },
    ["lancaster"] = {
        info = {maker = "Avro", title = "Lancaster", length = 21.1, year = 1941, wip = false},
        flight = {terminal_velocity = 200, max_speed = 400, thrust = 0.4, stabilisation = 0.001},
        controls = {roll = 0.005, pitch = 0.003, yaw = 0.004, ground_yaw = 0.2},
        landing_order_index = {1, 2},
        engine_startup_sequence = {2, 1, 3, 4},
        landing_speed = 0.8,
        exhaust = {type = "piston", init = 0.1, final = 0.1, force = 1},
        path = "MOD/planes/lancaster/",
        type = "plane",
        flares = 0,
        static_loadout = true,
        loadout = {
            {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}, {"b500_1_0"}
        },
        weapons = {
            ["turret1"] = {title = "Forward Turret", delay = 60 / 1150, idle = {-15, 0, 0}, sound = "gun0", ammo = 500, speed = 500, spread = 7},
            ["turret2"] = {title = "Mid Turret", delay = 60 / 1150, idle = {-15, 0, 0}, sound = "gun0", ammo = 500, speed = 500, spread = 7},
            ["turret3"] = {title = "Rear Turret", delay = 60 / 1150, idle = {0, 0, 0}, sound = "gun0", ammo = 500, speed = 500, spread = 7}
        },
    },
    ["f16"] = {
        info = {maker = "General Dynamics", title = "F-16 Fighting Falcon", length = 14.80, year = 1974, wip = false},
        flight = {terminal_velocity = 300, max_speed = 540, thrust = 1.1, stabilisation = 0.005},
        controls = {roll = 0.06, pitch = 0.03, yaw = 0.04, ground_yaw = 0.45},
        landing_order_index = {1, 2},
        exhaust = {type = "jet", init = 0.5, final = 0.1, force = 1},
        path = "MOD/planes/f16/",
        flares = {salvos = 6, size = 10, interval = 0.1, pause = 1.5, dispensers = {
            {from = "below", z = 0.83, x = 0.1, eject = {8, -20, 2}, pair = true},
        }},
        type = "plane",
        weapons = {
            ["cannon1"] = {title = "M61 Vulcan Cannon", shell = 0.18, delay = 60 / 6000, spinup = 0.3, sound = "cannon4", ammo = 750, speed = 750, spread = 5}
        },
        loadout = {
            {"aim9_1_0"}, 
            {"aim9_1_0"}, 
            {"aim9_1_0", "agm65_1_0", "mk82_3_0"}, 
            {"aim9_1_0", "mk82_3_0"}, 
            {"aim9_1_0", "mk82_3_0"}, 
            {"aim9_1_0", "agm65_1_0", "mk82_3_0"}, 
            {"aim9_1_0"}, 
            {"aim9_1_0"}
        },
    },

    ["su27"] = {
        info = {maker = "Sukhoi", title = "Su-27 Flanker", length = 21.9, year = 1985, wip = false},
        flight = {terminal_velocity = 300, max_speed = 540, thrust = 1.07, stabilisation = 0.005},
        controls = {roll = 0.06, pitch = 0.03, yaw = 0.04, ground_yaw = 0.1},
        landing_order_index = {1, 2, 3, 4},
        exhaust = {type = "jet", init = 0.5, final = 0.1, force = 1},
        path = "MOD/planes/su27/",
        flares = {salvos = 6, size = 10, interval = 0.1, pause = 1.5, dispensers = {
            {from = "above", z = 0.96, x = 0.01, eject = {6, 18, 2}, pair = true},
        }},
        type = "plane",
        weapons = {
            ["cannon1"] = {title = "GSh-30-1 autocannon", tracer = "green", shell = 0.26, delay = 60 / 1800, sound = "cannon4", ammo = 300, speed = 650, spread = 3}
        },
        loadout = {
            {"r73_1_0"}, 
            {"r73_1_0"}, 
            {"r73_1_0", "s8_12_0", "fab500_1_0"}, 
            {"r73_1_0", "s8_12_0", "fab500_1_0"}, 
            {"r73_1_0", "s8_12_0", "fab500_1_0"}, 
            {"r73_1_0", "s8_12_0", "fab500_1_0"}, 
            {"r73_1_0"}, 
            {"r73_1_0"}
        },
    },
    ["su25"] = {
        info = {maker = "Sukhoi", title = "Su-25 Frogfoot", length = 15.5, year = 1981, wip = false},
        controls = {roll = 0.04, pitch = 0.03, yaw = 0.015, ground_yaw = 0.1, lift = 0.15},
        flight = {terminal_velocity = 300, max_speed = 470, thrust = 0.6, stabilisation = 0.005},
        exhaust = {type = "turbofan", init = 0.15, final = 0.1, force = 20},
        landing_order_index = {1, 2, 1, 3, 4},
        landing_order_bool = {true, true, false, true, true},
        path = "MOD/planes/su25/",
        flares = {salvos = 8, size = 12, interval = 0.1, pause = 1.5, dispensers = {
            {from = "above", z = 0.62, x = 0.13, eject = {10, 16, 0}, pair = true},
            {from = "above", z = 0.85, x = 0.03, eject = {8, 18, 0}, pair = true},
        }},
        type = "plane",
        loadout = {
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}, 
            {"s8_12_0", "fab500_1_0"}
        },
        weapons = {
            ["cannon1"] = {title = "GSh-30-2 autocannon", tracer = "green", shell = 0.16, delay = 60 / 3000, sound = "cannon4", ammo = 400, speed = 650, spread = 4}
        },
    },
    ["mh53"] = {
        cabin_exit = true,
        info = {maker = "Sikorsky", title = "MH-53 Pave Low", length = 21, year = 1967, wip = false},
        controls = {roll = 0.0035, pitch = 0.002, yaw = 0.004},
        flight = {terminal_velocity = 250, max_speed = 240, acceleration = 0.066, brake = 0.092},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        landing_order_index = {1},
        path = "MOD/helicopters/mh53/",
        flares = {salvos = 6, size = 10, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.55, y = 0.3, eject = {15, 5, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["ah64"] = {
        info = {maker = "Boeing", title = "AH-64 Apache", length = 14.7, year = 1975, wip = false},
        controls = {roll = 0.005, pitch = 0.003, yaw = 0.006},
        flight = {terminal_velocity = 250, max_speed = 265, acceleration = 0.08, brake = 0.11},
        max_roll_angle = 1,
        exhaust = {type = "turbine", init = 0.15, final = 0.1, force = 20},
        loadout = {
            {"hydra_12_0", "agm114_4_0", "aim9_1_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0", "aim9_1_0"}
        },
        weapons = {
            ["turret1"] = {title = "M230 Chain Gun", shell = 0.23, delay = 60 / 625, idle = {0, -90, -8}, sound = "cannon1", ammo = 900, speed = 550, spread = 4}
        },
        path = "MOD/helicopters/ah64/",
        flares = {salvos = 6, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", side = -1, z = 0.68, y = 0.45, eject = {15, 3, 2}},
        }},
        type = "helicopter",
    },
    ["mi24"] = {
        info = {maker = "Mil", title = "Mi-24 Hind", length = 17.3, year = 1973, wip = false},
        controls = {roll = 0.0035, pitch = 0.003, yaw = 0.005},
        flight = {terminal_velocity = 250, max_speed = 265, acceleration = 0.08, brake = 0.11},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        max_roll_angle = 1,
        counter_rotation = -0.0005,
        landing_order_index = {1, 2, 1, 3},
        landing_order_bool = {true, true, false, true},
        loadout = {
            {"at6_2_0"}, 
            {"at6_2_0", "s8_12_0", "igla_3_0"}, 
            {"s8_12_0"}, 
            {"s8_12_0"}, 
            {"at6_2_0", "s8_12_0", "igla_3_0"}, 
            {"at6_2_0"}
        },
        weapons = {
            ["cannon1"] = {title = "GSh-30-2 autocannon", tracer = "green", shell = 0.19, delay = 60 / 2400, sound = "cannon4", ammo = 750, speed = 650, spread = 4}
        },
        path = "MOD/helicopters/mi24/",
        flares = {salvos = 6, size = 10, interval = 0.15, pause = 1.8, dispensers = {
            {from = "below", z = 0.66, x = 0.02, eject = {14, -8, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["ka52"] = {
        info = {maker = "Kamov", title = "Ka-52 Alligator", length = 13.5, year = 1997, wip = false},
        controls = {roll = 0.006, pitch = 0.003, yaw = 0.007},
        flight = {terminal_velocity = 250, max_speed = 260, acceleration = 0.08, brake = 0.11},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        max_roll_angle = 1,
        landing_order_index = {1, 2, 1, 3},
        landing_order_bool = {true, true, false, true},
        loadout = {
            {"igla_3_0"}, 
            {"s8_12_0", "igla_3_0", "vikhr_6_0"}, 
            {"s8_12_0"}, 
            {"s8_12_0"}, 
            {"s8_12_0", "igla_3_0", "vikhr_6_0"}, 
            {"igla_3_0"}
        },
        weapons = {
            ["cannon1"] = {title = "2A42 autocannon", tracer = "green", shell = 0.39, delay = 60 / 550, sound = "cannon5", ammo = 460, speed = 700, spread = 2.5}
        },
        path = "MOD/helicopters/ka52/",
        flares = {salvos = 6, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "tip", z = 0.42, y = 0.3, eject = {6, -14, 0}, pair = true},
        }},
        type = "helicopter",
    },

    ["uh60"] = {
        cabin_exit = true,
        info = {maker = "Sikorsky", title = "UH-60 Black Hawk", length = 15.26, year = 1974, wip = false},
        controls = {roll = 0.005, pitch = 0.003, yaw = 0.005},
        flight = {terminal_velocity = 250, max_speed = 255, acceleration = 0.08, brake = 0.11},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        path = "MOD/helicopters/uh60/",
        default_empty_loadout = true,
        flares = {salvos = 5, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.68, y = 0.5, eject = {15, 4, 2}, pair = true},
        }},
        type = "helicopter",
        loadout = {
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0"}
        },
    },
    ["v22"] = {
        cabin_exit = true,
        info = {maker = "Bell Boeing", title = "V-22 Osprey", length = 17.48, year = 1989, wip = false},
        controls = {roll = 0.005, pitch = 0.0015, yaw = 0.005},
        flight = {terminal_velocity = 200, max_speed = 185, stabilisation = 0.001, acceleration = 0.11},
        landing_order_index = {1, 2, 3, 1},
        landing_order_bool = {true, true, true, false},
        exhaust = {type = "turbine", init = 0.4, final = 0.3, force = 20},
        vtol_speed_change = 0.23,
        vtol_terminal_velocity = 250,
        vtol_max_speed = 400,
        vtol_controls = {roll = 0.02, pitch = 0.007, yaw = 0.02},
        vtol_acceleration = 0.2,
        vtol_clearance = 3.5,
        path = "MOD/helicopters/v22/",
        flares = {salvos = 5, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.72, y = 0.3, eject = {15, 5, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["uh1"] = {
        cabin_exit = true,
        info = {maker = "Bell", title = "UH-1 Huey", length = 12.8, year = 1956, wip = false},
        controls = {roll = 0.0055, pitch = 0.003, yaw = 0.0055},
        flight = {terminal_velocity = 250, max_speed = 200, acceleration = 0.084, brake = 0.115},
        exhaust = {type = "turbine", init = 0.2, final = 0.1, force = 20},
        path = "MOD/helicopters/uh1/",
        type = "helicopter",
    },
    ["ch47"] = {
        cabin_exit = true,
        startup_time = 10,
        stop_time = 20,
        info = {maker = "Boeing", title = "CH-47 Chinook", length = 15.9, year = 1961, wip = false},
        controls = {roll = 0.0035, pitch = 0.0015, yaw = 0.0045},
        flight = {terminal_velocity = 250, max_speed = 230, acceleration = 0.068, brake = 0.095},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        path = "MOD/helicopters/ch47/",
        flares = {salvos = 6, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.78, y = 0.25, eject = {15, 5, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["mi8"] = {
        cabin_exit = true,
        info = {maker = "Mil", title = "Mi-8 Hip", length = 18, year = 1967, wip = false},
        controls = {roll = 0.003, pitch = 0.002, yaw = 0.0045},
        flight = {terminal_velocity = 250, max_speed = 230, acceleration = 0.07, brake = 0.1},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        counter_rotation = 0.0001,
        max_roll_angle = 1,
        path = "MOD/helicopters/mi8/",
        default_empty_loadout = true,
        flares = {salvos = 6, size = 10, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.58, y = 0.3, eject = {14, 6, 2}, pair = true},
        }},
        type = "helicopter",
        loadout = {
            {"s8_12_0"},
            {"s8_12_0"},
            {"s8_12_0"},
            {"s8_12_0"},
            {"s8_12_0"},
            {"s8_12_0"},
        },
    },
    ["mh6"] = {
        info = {maker = "Boeing", title = "MH-6 Little Bird", length = 7.5, year = 1963, wip = false},
        controls = {roll = 0.0065, pitch = 0.0034, yaw = 0.0085},
        flight = {terminal_velocity = 200, max_speed = 215, acceleration = 0.1, brake = 0.135},
        exhaust = {type = "turbine", init = 0.2, final = 0, force = 20},
        counter_rotation = 0.002,
        loadout = {
            {"hydra_5_0", "agm114_2_0"}, 
            {"hydra_5_0", "agm114_2_0"}
        },
        path = "MOD/helicopters/mh6/",
        flares = {salvos = 4, size = 6, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.65, y = 0.45, eject = {15, 3, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["mi26"] = {
        cabin_exit = true,
        startup_time = 10,
        stop_time = 20,
        info = {maker = "Mil", title = "Mi-26 Halo", length = 30, year = 1977, wip = false},
        flight = {terminal_velocity = 250, max_speed = 215, acceleration = 0.055, brake = 0.08},
        controls = {roll = 0.0025, pitch = 0.0013, yaw = 0.0035},
        exhaust = {type = "turbine", init = 1, final = 0.1, force = 20},
        path = "MOD/helicopters/mi26/",
        flares = {salvos = 6, size = 10, interval = 0.15, pause = 1.8, dispensers = {
            {from = "below", z = 0.7, x = 0.03, eject = {8, -14, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["ah1z"] = {
        info = {maker = "Bell", title = "AH-1Z Viper", length = 13.87, year = 2000, wip = false},
        controls = {roll = 0.0055, pitch = 0.0032, yaw = 0.0063},
        flight = {terminal_velocity = 250, max_speed = 275, acceleration = 0.082, brake = 0.112},
        max_roll_angle = 1,
        exhaust = {type = "turbine", init = 0.15, final = 0.1, force = 20},
        loadout = {
            {"aim9_1_0"}, 
            {"agm114_4_0", "hydra_12_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"hydra_12_0", "agm114_4_0"}, 
            {"agm114_4_0", "hydra_12_0"}, 
            {"aim9_1_0"}
        },
        weapons = {
            ["turret1"] = {title = "M197 rotary cannon", shell = 0.19, delay = 60 / 730, idle = {0, 0, 0}, sound = "cannon4", ammo = 750, speed = 600, spread = 4}
        },
        path = "MOD/helicopters/ah1z/",
        flares = {salvos = 6, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "side", z = 0.62, y = 0.45, eject = {15, 3, 2}, pair = true},
        }},
        type = "helicopter",
    },
    ["ka50"] = {
        info = {maker = "Kamov", title = "Ka-50 Black Shark", length = 13.5, year = 1990, wip = false},
        controls = {roll = 0.006, pitch = 0.003, yaw = 0.007},
        flight = {terminal_velocity = 250, max_speed = 270, acceleration = 0.08, brake = 0.11},
        exhaust = {type = "turbine", init = 0.3, final = 0.1, force = 20},
        max_roll_angle = 1,
        landing_order_index = {1, 2, 1, 3},
        landing_order_bool = {true, true, false, true},
        loadout = {
            {"s8_12_0", "vikhr_6_0", "igla_3_0"}, 
            {"s8_12_0"}, 
            {"s8_12_0"}, 
            {"s8_12_0", "vikhr_6_0", "igla_3_0"}
        },
        weapons = {
            ["cannon1"] = {title = "2A42 autocannon", tracer = "green", shell = 0.39, delay = 60 / 550, sound = "cannon5", ammo = 460, speed = 700, spread = 2.5}
        },
        path = "MOD/helicopters/ka50/",
        flares = {salvos = 6, size = 8, interval = 0.15, pause = 1.8, dispensers = {
            {from = "tip", z = 0.42, y = 0.3, eject = {6, -14, 0}, pair = true},
        }},
        type = "helicopter",
    },
    ["206"] = {
        info = {maker = "Bell", title = "Bell 206 JetRanger", length = 10.15, year = 1967, wip = false},
        controls = {roll = 0.006, pitch = 0.0033, yaw = 0.007},
        flight = {terminal_velocity = 150, max_speed = 200, acceleration = 0.092, brake = 0.125},
        exhaust = {type = "turbine", init = 0.15, final = 0.1, force = 4},
        path = "MOD/helicopters/206/",
        type = "helicopter",
    },
}

function config_init()    
    if (param.startup_time == nil) then
        param.startup_time = 4
    end
    if (param.stop_time == nil) then
        param.stop_time = 14
    end

    if (param.landing_order_bool == nil) then
        if param.landing_order_index == nil then
            param.landing_order_bool = {}
        else
            local p = {}
            for i=1, #param.landing_order_index do
                table.insert(p, 1)
            end
            param.landing_order_bool = p
        end
    end
    if (param.landing_speed == nil) then
        param.landing_speed = 1.3
    end

    if param.type == "plane" then
        if (param.brake_force == nil) then
            param.brake_force = 0.171
        end
    end

    if param.type == "helicopter" or param.vtol_terminal_velocity ~= nil then
        if (param.counter_rotation == nil) then
            param.counter_rotation = 0.00035
        end
        if (param.max_roll_angle == nil) then
            param.max_roll_angle = 5
        end
        if (param.max_pitch_angle == nil) then
            param.max_pitch_angle = 2
        end
        if (param.roll_increase == nil) then
            param.roll_increase = 4
        end
        if (param.roll_decrease == nil) then
            param.roll_decrease = 10
        end
    end 

    param.flight.max_speed = (param.flight.max_speed or param.flight.terminal_velocity) / 3.6
    if param.flight.thrust ~= nil then
        param.flight.thrust = param.flight.thrust * 9.81
    end
    param.flight.terminal_velocity = param.flight.terminal_velocity / 3.6

    if param.vtol_terminal_velocity ~= nil then
        param.vtol_max_speed = (param.vtol_max_speed or param.vtol_terminal_velocity) / 3.6
        param.vtol_terminal_velocity = (param.vtol_terminal_velocity / 3.6)
    end
end