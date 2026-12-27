namespace Palier.Domain.Enums;

public enum Muscle
{
    Chest, Back, Shoulders, Biceps, Triceps, Forearms,
    Quads, Hamstrings, Glutes, Calves, Abs, Cardio
}

/// <summary>Decides how the load is drawn in the app and which step is realistic.</summary>
public enum Equipment
{
    Cable, Machine, Barbell, Dumbbell, Kettlebell, Bodyweight
}

public enum WorkoutSource { App, Claude }

public enum PlanRoutine { PushPullLegs, OneMusclePerDay, UpperLower, FullBody, PushPullLegsUpperLower, Custom }

/// <summary>What a day of the plan is called.</summary>
public enum PlanFocus { Push, Pull, Legs, Upper, Lower, FullBody, Chest, Back, Shoulders, Arms, LegsAbs, Custom }

public enum TrainingLevel { Beginner, Intermediate, Advanced }
