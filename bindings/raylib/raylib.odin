package simp_raylib

import simp "../../src"
import "core:fmt"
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

    simp.bind_variable(state, "VERSION", rl.VERSION, true)
}

rl_init_window :: proc(state: ^simp.State, arguments: []simp.Value) {
    args := arguments

    width, _ := simp.pop_i32(&args, 640)
    height, _ := simp.pop_i32(&args, 480)
    title, _ := simp.pop_string(&args, "Hello World")

    rl.InitWindow(width, height, fmt.ctprint(title))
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
    args := arguments

    colour, _ := simp.pop_array(&args)

    if len(colour) != 4 {
        state.log_proc(.Warning, "Expected an object with 4 elements!")
    }

    clear_colour := _get_colour_from_array(colour)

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
        state.log_proc(.Error, "Expected 3 arguments!")
        return
    }

    args := arguments

    arr_position, _ := simp.pop_array(&args)
    radius, _ := simp.pop_f32(&args)
    arr_colour, _ := simp.pop_array(&args)

    position := _get_vector_from_array(arr_position)
    colour := _get_colour_from_array(arr_colour)

    rl.DrawCircleV(position, radius, colour)
}

@(private)
_get_colour_from_array :: proc(arr: ^simp.Array) -> Colour {
    colour: Colour

    red, red_ok := simp.array_get(arr, 0)
    green, green_ok := simp.array_get(arr, 1)
    blue, blue_ok := simp.array_get(arr, 2)
    alpha, alpha_ok := simp.array_get(arr, 3)

    colour.r = red_ok ? u8(red.(int)) : 0
    colour.g = green_ok ? u8(green.(int)) : 0
    colour.b = blue_ok ? u8(blue.(int)) : 0
    colour.a = alpha_ok ? u8(alpha.(int)) : 255

    return colour
}

@(private)
_get_vector_from_array :: proc(arr: ^simp.Array) -> rl.Vector2 {
    vector: rl.Vector2

    x, x_ok := simp.array_get(arr, 0)
    y, y_ok := simp.array_get(arr, 1)

    vector.x = x_ok ? f32(x.(f64)) : 0
    vector.y = y_ok ? f32(y.(f64)) : 0

    return vector
}
