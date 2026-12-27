unit KM_AndroidHeap;
{$mode delphi}
// Amortized growth for large reallocations, like Delphi's FastMM does.
// FPC's default heap on Android reallocates large blocks with mmap/copy/munmap on every resize,
// which makes code that grows strings/arrays step by step quadratic (e.g. the PascalScript compiler
// appends bytecode one byte at a time: a big mission script took minutes to compile).
// No single block may be larger than MAX_BLOCK, see there.
// Must be the first unit after cthreads in the library uses clause.
interface

implementation

const
  BIG_BLOCK = 64 * 1024; // smaller blocks are handled well by the FPC heap itself
  // The game needs 40 MB at once for the largest maps. A broken save can ask for gigabytes. That has to end in an exception,
  // because the system ends an app that takes too much memory
  MAX_BLOCK = 256 * 1024 * 1024;
  NO_BLOCK = High(PtrInt); // Nobody has that much, so the FPC heap itself raises its EOutOfMemory

var
  gOldMM: TMemoryManager;


function LimitedGetMem(aSize: PtrUInt): Pointer;
begin
  if aSize > MAX_BLOCK then
    aSize := NO_BLOCK;
  Result := gOldMM.GetMem(aSize);
end;


function AmortizedReAllocMem(var p: Pointer; aSize: PtrUInt): Pointer;
var
  cur, alloc: PtrUInt;
  np: Pointer;
begin
  if aSize > MAX_BLOCK then
    Exit(gOldMM.GetMem(NO_BLOCK));
  if (p = nil) or (aSize < BIG_BLOCK) then
    Exit(gOldMM.ReAllocMem(p, aSize));

  cur := gOldMM.MemSize(p);
  // Grow: reserve 25% more so that following small grows don't move the block again
  if aSize > cur then
  begin
    alloc := aSize + aSize div 4;
    np := gOldMM.GetMem(alloc);
    if np = nil then
      Exit(gOldMM.ReAllocMem(p, aSize));
    Move(p^, np^, cur);
    gOldMM.FreeMem(p);
    p := np;
    Exit(p);
  end;

  // Shrink a lot: give memory back. Small shrink: keep the block as is
  if aSize < cur div 2 then
    Exit(gOldMM.ReAllocMem(p, aSize));

  Result := p;
end;


procedure Install;
var
  mm: TMemoryManager;
begin
  GetMemoryManager(gOldMM);
  mm := gOldMM;
  mm.GetMem := LimitedGetMem;
  mm.ReAllocMem := AmortizedReAllocMem;
  SetMemoryManager(mm);
end;


initialization
  Install;

end.
