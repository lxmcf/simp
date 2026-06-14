package simp

import "core:fmt"
import "core:mem"
import "core:mem/virtual"
import "core:os"
import "core:path/filepath"
import "core:strconv"
import "core:strings"
import "core:time"

// -----------------------------------------------------------------------------
// Core types
// -----------------------------------------------------------------------------

DEFAULT_RETURN_VALUE :: Null_Value{}

Object :: map[string]Value
Array :: [dynamic]Value

Type_Value :: enum {
    Int,
    Float,
    String,
    Bool,
    Object,
    Array,
    Pointer,
    Null,
    Function,
    Type,
}

Null_Value :: distinct struct{}

Value :: union {
    Null_Value,
    f64,
    int,
    string,
    bool,
    ^Object,
    ^Array,
    rawptr, // Intended for better SIMP -> Odin/C interop... Maybe?
    ^f64,
    ^f32,
    ^int,
    ^i32,
    ^string,
    ^bool,
    Type_Value,
}

Variable_Slot :: struct {
    value:    Value,
    is_const: bool,
    decl_pc:  int, // Declaration position
}

Function_Def :: struct {
    arguments: []string,
    position:  int,
}

// -----------------------------------------------------------------------------
// State types
// -----------------------------------------------------------------------------
StateFlags :: enum {
    NoExit,
    NoPull,
    NoSleep,
}

StateSet :: bit_set[StateFlags]

State :: struct {
    // Scopes & Memory
    scopes:           [dynamic]map[string]Variable_Slot,
    scope_pool:       [dynamic]map[string]Variable_Slot,
    functions:        map[string]Function_Def,
    native_procs:     map[string]Native_Proc,
    arena:            virtual.Arena,
    allocator:        mem.Allocator,
    string_cache:     map[string]string,

    // Tracked Resources
    argument_stack:   [dynamic]Value,
    tracked_objects:  map[^Object]bool,
    tracked_arrays:   map[^Array]bool,

    // Performance Optimization & AST
    jump_table:       []int,
    literals:         []Value,
    imported_scripts: [dynamic]string,
    tokens:           [dynamic]Token,
    position:         int,

    // State Machine
    is_sleeping:      bool,
    sleep_timer:      f64,
    should_close:     bool,
    return_value:     Value,
    is_returning:     bool,
    is_exiting:       bool,
    exit_value:       int,

    // Debug and Settings
    log_proc:         Log_Proc,
    flags:            StateSet,
}

// -----------------------------------------------------------------------------
// Lifecycle Management
// -----------------------------------------------------------------------------

state_get_exit_code :: proc(state: ^State) -> int {
    return state.exit_value
}

state_init :: proc(state: ^State, flags: StateSet = {}) {
    if state.log_proc == nil {
        state.log_proc = default_log_proc
    }

    if memory_error := virtual.arena_init_growing(&state.arena); memory_error != .None {
        message := fmt.tprintf("Failed to initialise state with error: %v", memory_error)
        state.log_proc(.Fatal, message)
        return
    }

    state.allocator = virtual.arena_allocator(&state.arena)
    append(&state.scopes, make(map[string]Variable_Slot))

    state.flags = flags
}

state_destroy :: proc(state: ^State) {
    for scope in state.scopes {
        delete(scope)
    }
    delete(state.scopes)

    for scope in state.scope_pool {
        delete(scope)
    }
    delete(state.scope_pool)

    for _, function in state.functions {
        for argument in function.arguments {
            delete(argument)
        }
        delete(function.arguments)
    }
    delete(state.functions)
    delete(state.native_procs)

    delete(state.argument_stack)

    if state.jump_table != nil {
        delete(state.jump_table)
    }

    if state.literals != nil {
        delete(state.literals)
    }

    for tracked_object in state.tracked_objects {
        delete(tracked_object^)
        free(tracked_object)
    }
    delete(state.tracked_objects)

    for tracked_array in state.tracked_arrays {
        delete(tracked_array^)
        free(tracked_array)
    }
    delete(state.tracked_arrays)

    delete(state.string_cache)
    virtual.arena_destroy(&state.arena)

    if state.tokens != nil {
        delete(state.tokens)
    }

    for script in state.imported_scripts {
        delete(script)
    }
    delete(state.imported_scripts)
}

// -----------------------------------------------------------------------------
// Source Loading & Execution
// -----------------------------------------------------------------------------

state_load_string :: proc(state: ^State, script_data: string, filename: string) -> bool {
    if state.tokens != nil {
        delete(state.tokens)
    }

    for script in state.imported_scripts {
        delete(script)
    }
    clear(&state.imported_scripts)

    if state.jump_table != nil {
        delete(state.jump_table)
    }

    magic_header_length := len(MAGIC_HEADER)
    is_binary := len(script_data) >= magic_header_length && script_data[:magic_header_length] == MAGIC_HEADER

    if is_binary {
        persistent_binary := strings.clone(script_data)
        append(&state.imported_scripts, persistent_binary)

        _deserialise_bytecode(state, persistent_binary[magic_header_length:])
    } else {
        visited_files := make(map[string]bool, 16, context.temp_allocator)
        temporary_tokens, tokenisation_success := _tokenise_and_resolve(state, script_data, filename, &visited_files)

        if !tokenisation_success {
            state.should_close = true
            return false
        }

        state.tokens = make([dynamic]Token, len(temporary_tokens))
        copy(state.tokens[:], temporary_tokens)

        state.jump_table = _compute_tables(state.tokens[:], context.allocator)
    }

    state.literals = make([]Value, len(state.tokens))
    _compute_literals(state, 0)

    state.position = 0
    state.is_sleeping = false
    state.sleep_timer = 0
    state.should_close = false

    return true
}

state_load_file :: proc(state: ^State, filename: string) -> bool {
    file_data, read_error := os.read_entire_file(filename, context.allocator)
    if read_error != nil {
        message := fmt.tprintf("Failed to read script file: %s", filename)
        state.log_proc(.Fatal, message)

        return false
    }
    defer delete(file_data, context.allocator)

    slash_index := strings.last_index_any(filename, filepath.SEPARATOR_CHARS)
    name := filepath.stem(filename[slash_index + 1:])

    return state_load_string(state, string(file_data), name)
}

state_execute :: proc(state: ^State) {
    for state_step(state, 0.016, 100_000) {
        if state.is_sleeping && state.sleep_timer > 0 {
            sleep_duration := time.Duration(state.sleep_timer * f64(time.Millisecond))
            time.sleep(sleep_duration)

            state.sleep_timer = 0
            state.is_sleeping = false
        }
    }
}

state_evaluate_string :: proc(state: ^State, script: string, filename: string) -> bool {
    old_position := state.position
    old_is_sleeping := state.is_sleeping
    old_sleep_timer := state.sleep_timer
    old_should_close := state.should_close
    old_length := len(state.tokens)

    defer {
        if old_position >= old_length {
            state.position = len(state.tokens)
        } else {
            state.position = old_position
        }

        state.is_sleeping = old_is_sleeping
        state.sleep_timer = old_sleep_timer
        state.should_close = old_should_close
    }

    visited_files := make(map[string]bool, 16, context.temp_allocator)
    temporary_tokens, tokenisation_success := _tokenise_and_resolve(state, script, filename, &visited_files)

    if !tokenisation_success {
        state.should_close = false
        return false
    }

    if state.tokens == nil {
        state.tokens = make([dynamic]Token)
    }

    old_total_tokens := len(state.tokens)

    for token in temporary_tokens {
        append(&state.tokens, token)
    }

    if state.jump_table != nil {
        delete(state.jump_table)
    }
    state.jump_table = _compute_tables(state.tokens[:], context.allocator)

    if state.literals != nil {
        delete(state.literals)
    }
    state.literals = make([]Value, len(state.tokens))
    _compute_literals(state, 0)

    state.position = old_total_tokens
    state.is_sleeping = false
    state.sleep_timer = 0
    state.should_close = false

    state_execute(state)

    return true
}

// -----------------------------------------------------------------------------
// State Calls
// -----------------------------------------------------------------------------
call_user_function :: proc(state: ^State, name: string, arguments: []Value = nil) -> (Value, bool) {
    if name not_in state.functions {
        return DEFAULT_RETURN_VALUE, false
    }

    parser := Parser {
        tokens   = state.tokens[:],
        position = state.position,
    }

    old_is_returning := state.is_returning
    old_return_value := state.return_value

    result := _call_user_function(state, &parser, name, arguments)

    state.is_returning = old_is_returning
    state.return_value = old_return_value

    return result, true
}

get_user_variable :: proc(state: ^State, name: string) -> (Value, bool) #optional_ok {
    if _has_var(state, name) {
        return _get_var(state, name), true
    }

    return DEFAULT_RETURN_VALUE, false
}

set_user_variable :: proc(state: ^State, name: string, value: Value) {
    _set_var(state, name, value)
}

// -----------------------------------------------------------------------------
// State Stepping
// -----------------------------------------------------------------------------

state_step :: proc(state: ^State, delta_time: f64, max_operations: int = 256) -> bool {
    if state.should_close || state.position >= len(state.tokens) {
        return false
    }

    if state.is_sleeping {
        state.sleep_timer -= delta_time

        if state.sleep_timer <= 0 {
            state.is_sleeping = false
        } else {
            return true
        }
    }

    parser := Parser {
        tokens   = state.tokens[:],
        position = state.position,
    }

    operations_this_frame := 0

    for parser.position < len(parser.tokens) && !state.should_close {
        operations_this_frame += 1

        if operations_this_frame > max_operations {
            state.is_sleeping = true
            state.sleep_timer = 0
            state.position = parser.position

            return true
        }

        next_token_type := _peek_ahead(&parser).type
        if next_token_type == .Newline || next_token_type == .Colon {
            _advance(&parser)
            continue
        }

        if !_parse_statement(state, &parser) {
            state.should_close = true

            return false
        }

        if state.is_sleeping {
            state.position = parser.position
            return true
        }
    }

    state.position = parser.position

    return false
}

@(private = "file")
_compute_literals :: proc(state: ^State, start_index: int) {
    for i := start_index; i < len(state.tokens); i += 1 {
        tok := state.tokens[i]

        if tok.type == .Number {
            if strings.contains(tok.text, ".") {
                val, _ := strconv.parse_f64(tok.text)
                state.literals[i] = val
            } else {
                val, _ := strconv.parse_int(tok.text, 10)
                state.literals[i] = val
            }
        } else if tok.type == .String {
            state.literals[i] = intern_string(state, tok.text)
        }
    }
}
