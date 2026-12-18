package main

Timer :: struct {
	active: bool,
	time  : int,
}

Ticker :: struct {
	active    : bool,
	time      : int,
	reset_time: int,
}

TimerHandle :: distinct int
TickerHandle :: distinct int


@(private = "file")
timers := [128]Timer{}

@(private = "file")
tickers := [128]Ticker{}

new_timer :: proc(time: int = 0) -> TimerHandle {
	for &timer, i in timers {
		if !timer.active {
			timer.active = true
			timer.time = time
			return TimerHandle(i)
		}
	}
	return -1
}

new_ticker :: proc(
	reset_time: int,
	initial_time: int = 0,
	loc := #caller_location,
) -> TickerHandle {
	for &ticker, i in tickers {
		if !ticker.active {
			ticker.active = true
			ticker.time = initial_time
			ticker.reset_time = reset_time
			return TickerHandle(i)
		}
	}
	panic("ran out of tickers", loc)
}

// tick down both timers and tickers by 1
tick_timers :: proc() {
	for &timer in timers {
		if timer.active {
			timer.time -= 1
			if timer.time < 0 do timer.time = 0
		}
	}
	for &ticker in tickers {
		if ticker.active {
			ticker.time -= 1
			if ticker.time < 0 do ticker.time = ticker.reset_time
		}
	}
}

get_time :: proc {
	get_ticker_time,
	get_timer_time,
}

get_timer_time :: proc(handle: TimerHandle) -> int {
	return timers[handle].time
}

get_ticker_time :: proc(handle: TickerHandle) -> int {
	return tickers[handle].time
}

done :: proc(handle: TimerHandle) -> bool {
	return timers[int(handle)].time == 0
}

ticked :: proc(handle: TickerHandle) -> bool {
	return tickers[int(handle)].time == 0
}


reset_ticker :: proc(handle: TickerHandle) {
	tickers[int(handle)].time = tickers[int(handle)].reset_time
}

set_timer :: proc(handle: TimerHandle, time: int) {
	timers[int(handle)].time = time
}
