using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261227201343_SharedExercises : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string[]>(
            name: "how_to_en",
            schema: "palier",
            table: "exercises",
            type: "text[]",
            nullable: false,
            defaultValue: new string[0]);

        migrationBuilder.AddColumn<string[]>(
            name: "how_to_fr",
            schema: "palier",
            table: "exercises",
            type: "text[]",
            nullable: false,
            defaultValue: new string[0]);

        migrationBuilder.AddColumn<string>(
            name: "library_id",
            schema: "palier",
            table: "exercises",
            type: "character varying(10)",
            maxLength: 10,
            nullable: true);

        migrationBuilder.AddColumn<string>(
            name: "picture_version",
            schema: "palier",
            table: "exercises",
            type: "character varying(16)",
            maxLength: 16,
            nullable: true);

        migrationBuilder.CreateTable(
            name: "exercise_pictures",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                exercise_id = table.Column<Guid>(type: "uuid", nullable: false),
                file = table.Column<byte[]>(type: "bytea", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_exercise_pictures", x => x.id);
                table.ForeignKey(
                    name: "fk_exercise_pictures_exercises_exercise_id",
                    column: x => x.exercise_id,
                    principalSchema: "palier",
                    principalTable: "exercises",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_exercise_pictures_exercise_id",
            schema: "palier",
            table: "exercise_pictures",
            column: "exercise_id",
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "exercise_pictures",
            schema: "palier");

        migrationBuilder.DropColumn(
            name: "how_to_en",
            schema: "palier",
            table: "exercises");

        migrationBuilder.DropColumn(
            name: "how_to_fr",
            schema: "palier",
            table: "exercises");

        migrationBuilder.DropColumn(
            name: "library_id",
            schema: "palier",
            table: "exercises");

        migrationBuilder.DropColumn(
            name: "picture_version",
            schema: "palier",
            table: "exercises");
    }
}
