package simp_raylib

import simp "../../src"
import "core:fmt"
import "core:strings"
import rl "vendor:raylib"

Colour :: rl.Color

load_raylib :: proc(state: ^simp.State) {
    simp.bind_native_proc(state, "init_window", rl_init_window)
    simp.bind_native_proc(state, "close_window", rl_close_window)

    simp.bind_native_proc(state, "begin_drawing", rl_begin_drawing)
    simp.bind_native_proc(state, "end_drawing", rl_end_drawing)

    simp.bind_native_proc(state, "clear_background", rl_clear_background)
    simp.bind_native_proc(state, "window_should_close", rl_window_should_close)
    simp.bind_native_proc(state, "get_frame_time", rl_get_frame_time)
    simp.bind_native_proc(state, "draw_circle", rl_draw_circle)

    simp.bind_variable(state, "VERSION", rl.VERSION, true)
}

rl_init_window :: proc(state: ^simp.State, arguments: []simp.Value) {
    args := arguments

    width, _ := simp.pop_i32(&args, 640)
    height, _ := simp.pop_i32(&args, 480)
    title, _ := simp.pop_string(&args, "Hello World")

    c_title := strings.clone_to_cstring(title, context.temp_allocator)
    rl.InitWindow(width, height, c_title)
}

rl_close_window :: proc(state: ^simp.State, arguments: []simp.Value) {
    rl.CloseWindow()
}

rl_begin_drawing :: proc(state: ^simp.State, arguments: []simp.Value) {
    rl.BeginDrawing()
}

rl_end_drawing :: proc(state: ^simp.State, arguments: []simp.Value) {
    rl.EndDrawing()
}

rl_clear_background :: proc(state: ^simp.State, arguments: []simp.Value) {
    if len(arguments) < 1 {
        rl.ClearBackground(rl.BLACK)
        return
    }

    args := arguments
    clear_colour_arr, ok := simp.pop_array(&args)

    clear_colour := ok ? _get_colour_from_array(clear_colour_arr) : rl.BLACK
    rl.ClearBackground(clear_colour)
}

rl_window_should_close :: proc(state: ^simp.State, arguments: []simp.Value) -> simp.Value {
    return rl.WindowShouldClose()
}

rl_get_frame_time :: proc(state: ^simp.State, arguments: []simp.Value) -> simp.Value {
    return f64(rl.GetFrameTime())
}

rl_draw_circle :: proc(state: ^simp.State, arguments: []simp.Value) {
    if len(arguments) != 3 {
        state.log_proc(.Error, "Expected exactly 3 arguments for draw_circle")
        return
    }

    args := arguments

    arr_position, pos_ok := simp.pop_array(&args)
    radius, rad_ok := simp.pop_f32(&args)
    arr_colour, col_ok := simp.pop_array(&args)

    if !pos_ok || !rad_ok || !col_ok {
        state.log_proc(.Warning, "Invalid parameter types passed to draw_circle")
        return
    }

    position := _get_vector_from_array(arr_position)
    colour := _get_colour_from_array(arr_colour)

    rl.DrawCircleV(position, radius, colour)
}

@(private)
_get_colour_from_array :: proc(arr: ^simp.Array) -> Colour {
    colour := rl.BLACK
    if arr == nil {
        return colour
    }

    get_channel :: proc(arr: ^simp.Array, idx: int, default: u8) -> u8 {
        if idx >= len(arr^) {
            return default
        }

        val := arr^[idx]

        #partial switch run_val in val {
        case int:
            return u8(run_val)
        case f64:
            return u8(run_val)
        }
        return default
    }

    colour.r = get_channel(arr, 0, 0)
    colour.g = get_channel(arr, 1, 0)
    colour.b = get_channel(arr, 2, 0)
    colour.a = get_channel(arr, 3, 255)

    return colour
}

@(private)
_get_vector_from_array :: proc(arr: ^simp.Array) -> rl.Vector2 {
    vector: rl.Vector2 = {0, 0}

    if arr == nil || len(arr^) < 2 {
        return vector
    }

    get_float :: proc(val: simp.Value) -> f32 {
        #partial switch run_val in val {
        case f64:
            return f32(run_val)

        case int:
            return f32(run_val)
        }

        return 0
    }

    vector.x = get_float(arr^[0])
    vector.y = get_float(arr^[1])

    return vector
}
