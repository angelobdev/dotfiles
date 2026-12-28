.pragma library

// The events of a day and what an answer of calendar.py changes. Calendar.qml asks and keeps them.

// { start, end } of the local day of date, in milliseconds: days are not all 24 hours.
function day(date) {
    return {
        start: new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime(),
        end: new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1).getTime()
    };
}

// An event without a length counts on the day it starts.
function touches(event, span) {
    return event.start < span.end && (event.end > span.start || event.start >= span.start);
}

// All-day events first, then by start.
function forDay(events, date) {
    const span = day(date);
    return events.filter(event => touches(event, span)).sort((a, b) => Number(b.allDay) - Number(a.allDay) || a.start - b.start);
}

function hasEvents(events, date) {
    const span = day(date);
    return events.some(event => touches(event, span));
}

// { events, error } after an answer: accounts that could not be read keep the events they had, instead of silently
// losing them.
function merged(data, events) {
    const failed = data.sources.filter(source => source.error);
    const ids = failed.map(source => source.uid);
    return {
        events: data.events.concat(events.filter(event => ids.includes(event.source))),
        error: failed.map(source => source.name + ": " + source.error).join("\n")
    };
}
